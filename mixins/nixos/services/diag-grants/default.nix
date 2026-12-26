{ pkgs, config, flake, lib, ... }:
# Grant-based diagnosis for agent containers (SSH-style + self only).
#
# Agent sessions run only in containers; hosts hold no agentic tooling. When an
# agent needs host-level diagnosis, YJ grants it explicitly and temporarily from
# the agent container's host (edger / pc):
#
#   for THIS host's own containers (over incusbr0, ephemeral key):
#                         sudo diag-grant self 1h
#   outbound SSH proxy from THIS host's containers to ANY host (mesh or external):
#                         sudo diag-grant <user>@<host>[:port] 1h
#   list all grants (no sudo needed):
#                         diag-grant              (or: diag-grant list)
#   revoke one or all:    sudo diag-grant revoke <target|port|all>
#   from the container:   ssh <host>              (or: diag <host>)
#
# Every grant generates a fresh ephemeral ed25519 keypair under /run (tmpfs —
# reboot revokes all) and verifies SSH reachability immediately on grant.
#
# Pieces:
#   diag-grant            unified operator script (self + outbound SSH grants).
#                         Self grant lives in /run/diag-grants.d; outbound SSH
#                         proxy grants live in /run/diag-ssh.
#   diag-ssh              outbound ephemeral SSH proxy backend & compatibility
#                         wrapper (used by diag-grant for <user>@<host> targets
#                         and by systemd expiry timers).
#   yjpark-grants-akc     sshd AuthorizedKeysCommand for yjpark: emits the
#                         unexpired ephemeral self grant IN ADDITION to the
#                         static authorized_keys file (laptop keys keep working).
#   host-diag-status      read-only status of active grants on this host + runbook;
#                         exposed to agents as the kudo `host-diag` recipe.
#   yolo-hostname-push    pushes /etc/incus-hostname into the yolo container on
#                         Incus hosts (read by starship badge and dsh-web-urls).
let
  inherit (flake) inputs;

  scripts = inputs.autowire.gatherScriptPackages_bash pkgs ./.;
  scriptExe =
    name:
    lib.findFirst (s: s.name == name) (throw "script ${name} not found in ./.") scripts;

  # sshd's auth_secure_path rejects AuthorizedKeysCommand paths containing
  # any group-writable directory — and current NixOS daemon hosts mount
  # /nix/store as 1775 root:nixbld. Stage a real copy (not a symlink, which
  # stat() follows into /nix/store) into root-owned 0755 /run/diag-grants
  # before sshd starts.
  akcDir = "/run/diag-grants";
  # sshd runs AuthorizedKeysCommand with PATH=/usr/bin:/bin:..., which has no
  # coreutils/openssh on NixOS. Inject a store-backed PATH right after the
  # shebang when staging the script.
  stageAkc = name: ''
    ${pkgs.gawk}/bin/awk -v path='export PATH="${lib.makeBinPath [ pkgs.coreutils pkgs.openssh pkgs.gawk ]}:$PATH"' \
      'NR==1 { print; print path; next } { print }' \
      ${scriptExe name}/bin/${name} > ${akcDir}/.${name}
    chmod 0755 ${akcDir}/.${name}
    chown root:root ${akcDir}/.${name}
    mv ${akcDir}/.${name} ${akcDir}/${name}
  '';
in
{
  environment.systemPackages = scripts ++ [ pkgs.jq ];

  # Preserve SSH_AUTH_SOCK across `sudo diag-grant <user>@<host>` so YJ's
  # local or forwarded SSH agent installs ephemeral keys without a password prompt.
  security.sudo.extraConfig = ''
    Defaults env_keep += "SSH_AUTH_SOCK"
  '';

  systemd.tmpfiles.rules = [
    "d /run/diag-grants.d 0755 root root -"
    "d /run/diag-ssh 0755 root root -"
  ];

  # diag-ssh: temporary TCP relay on the incus bridge gateway so agent containers
  # can reach any target host (mesh or public IP) with an ephemeral key without
  # container egress proxies mangling port 22. Each grant starts diag-ssh@<port>.socket
  # with /run/diag-ssh/<port>/env holding TARGET_IP / TARGET_PORT, and a transient
  # timer that calls 'diag-ssh expire <port>'.
  systemd.sockets."diag-ssh@" = {
    description = "diag-ssh bridge listener (%i)";
    listenStreams = [ "10.100.0.1:%i" ];
    socketConfig.FreeBind = true;
  };
  systemd.services."diag-ssh@" = {
    description = "diag-ssh TCP proxy (%i) to granted target";
    unitConfig.ConditionPathExists = "/run/diag-ssh/%i/env";
    serviceConfig = {
      DynamicUser = true;
      EnvironmentFile = "/run/diag-ssh/%i/env";
      ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd \${TARGET_IP}:\${TARGET_PORT}";
    };
  };

  systemd.services.sshd.preStart = ''
    install -d -m 0755 -o root -g root ${akcDir}
    ${stageAkc "yjpark-grants-akc"}
  '';

  # Unprivileged user the AuthorizedKeysCommand runs as. Reads only world-readable
  # grant metadata in /run/diag-grants.d; no shell, no home.
  users.users.grants-akc = {
    isSystemUser = true;
    group = "grants-akc";
    shell = "${pkgs.shadow}/bin/nologin";
    description = "runs the diag-grants sshd AuthorizedKeysCommand";
  };
  users.groups.grants-akc = { };

  # Ephemeral `self` grant for yjpark is looked up by command in addition to
  # the static authorized_keys file (which sshd still consults first).
  services.openssh.extraConfig = ''
    Match User yjpark
      AuthorizedKeysCommand ${akcDir}/yjpark-grants-akc %u
      AuthorizedKeysCommandUser grants-akc
  '';

  # Stamp the host name inside the agent container (read by the starship incus
  # badge and dsh-web-urls, which containers cannot derive themselves — the
  # incus bridge gateway is 10.100.0.1 on every host). Quietly skips when the
  # container is not up.
  systemd.services.yolo-hostname-push = lib.mkIf config.virtualisation.incus.enable {
    description = "Push host stamp (/etc/incus-hostname) into agent container";
    after = [ "incus.service" ];
    wants = [ "incus.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      Restart = "on-failure";
      RestartSec = 10;
    };
    script = ''
      ${pkgs.incus}/bin/incus info yolo >/dev/null 2>&1 || exit 0
      printf '%s\n' '${config.networking.hostName}' | \
        ${pkgs.incus}/bin/incus file push - yolo/etc/incus-hostname
    '';
  };
}
