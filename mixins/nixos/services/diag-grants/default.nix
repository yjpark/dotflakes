{ pkgs, config, flake, lib, ... }:
# Grant-based diagnosis for agent containers (design: bean flakes-uo8k).
#
# Agent sessions run only in containers; hosts hold no agentic tooling. When an
# agent needs host-level diagnosis, YJ grants it explicitly and temporarily:
#
#   on the TARGET host:   sudo diag-grant <source-host> 1h
#   for THIS host's own containers (over incusbr0, not tailscale hairpin):
#                         sudo diag-grant self 1h
#   outbound SSH proxy from THIS host's containers to an unmanaged host:
#                         sudo diag-grant <user>@<host>[:port] 1h
#   list all grants (no sudo needed):
#                         diag-grant              (or: diag-grant list)
#   revoke one or all:    sudo diag-grant revoke <target|port|all>
#   from a container on the source host:
#     ssh -i ~/.ssh/yolo_diag -o IdentitiesOnly=yes yjpark@<target>
#
# Pieces:
#   diag-grant            unified operator script (inbound + outbound grants).
#                         Inbound grants live in /run/diag-grants.d; outbound
#                         SSH proxy grants live in /run/diag-ssh (tmpfs —
#                         reboot revokes all).
#   diag-ssh              outbound ephemeral SSH proxy backend & compatibility
#                         wrapper (used by diag-grant for <user>@<host> targets
#                         and by existing systemd expiry timers).
#   yjpark-grants-akc     sshd AuthorizedKeysCommand for yjpark: emits
#                         unexpired grants IN ADDITION to the static
#                         authorized_keys file (laptop keys keep working).
#   grants-ro + akc/cmd   a forced-command account any mesh host may ssh to,
#                         which answers only the CALLER's own grant status
#                         (identified by source IP, not key material). This is
#                         what host-diag-status and the kudo recipe query.
#   host-diag-status      read-only status over all mesh hosts + the runbook;
#                         exposed to agents as the kudo `host-diag` recipe on
#                         the pc/edger host nodes.
#   yolo-diag.key (sops)  shared agent keypair, private half pushed into agent
#                         containers as ~/.ssh/yolo_diag by yolo-diag-key-push.
#
# Authorization surface: only the grant-gated shared key can authenticate
# beyond YJ's laptop keys, and only from the granted host's tailscale IP
# (container egress exits via the host's clash, so the source IP is the
# host's). Enforcement is solely the target's grant file; grants-ro answers
# self-status only and grants no access by itself.
let
  inherit (flake) inputs;
  inherit (inputs) self;

  scripts = inputs.autowire.gatherScriptPackages_bash pkgs ./.;
  scriptExe =
    name:
    lib.findFirst (s: s.name == name) (throw "script ${name} not found in ./.") scripts;

  # sshd's auth_secure_path rejects AuthorizedKeysCommand paths containing
  # any group-writable directory — and current NixOS daemon hosts mount
  # /nix/store as 1775 root:nixbld. Stage real copies (not symlinks, which
  # stat() follows into /nix/store) into root-owned 0755 /run/diag-grants
  # before sshd starts.
  akcDir = "/run/diag-grants";
  # sshd runs AuthorizedKeysCommand with PATH=/usr/bin:/bin:..., which has no
  # coreutils/openssh on NixOS. Inject a store-backed PATH right after the
  # shebang when staging the scripts.
  stageAkc = name: ''
    ${pkgs.gawk}/bin/awk -v path='export PATH="${lib.makeBinPath [ pkgs.coreutils pkgs.openssh pkgs.gawk ]}:$PATH"' \
      'NR==1 { print; print path; next } { print }' \
      ${scriptExe name}/bin/${name} > ${akcDir}/.${name}
    chmod 0755 ${akcDir}/.${name}
    chown root:root ${akcDir}/.${name}
    mv ${akcDir}/.${name} ${akcDir}/${name}
  '';

  hasYoloDiagKey = builtins.pathExists (
    self + "/nixos/hosts/${config.networking.hostName}/secrets/yolo-diag.key"
  );
in
{
  environment.systemPackages = scripts ++ [ pkgs.jq ];

  systemd.tmpfiles.rules = [
    "d /run/diag-grants.d 0755 root root -"
    "d /run/diag-ssh 0755 root root -"
  ];

  # diag-ssh (flakes-huje): temporary TCP relay on the incus bridge gateway so
  # agent containers can reach unmanaged public-IP hosts (e.g. a fresh VPS)
  # without headscale or the container's HTTP egress proxy mangling port 22.
  # Each grant starts diag-ssh@<port>.socket with /run/diag-ssh/<port>/env
  # holding TARGET_IP / TARGET_PORT, and a transient timer that calls
  # 'diag-ssh expire <port>'.
  systemd.sockets."diag-ssh@" = {
    description = "diag-ssh bridge listener (%i)";
    listenStreams = [ "10.100.0.1:%i" ];
    socketConfig.FreeBind = true;
  };
  systemd.services."diag-ssh@" = {
    description = "diag-ssh TCP proxy (%i) to unmanaged target";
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
    ${stageAkc "grants-ro-accept-akc"}
  '';

  # Unprivileged user the AuthorizedKeysCommand entries run as. Commands only
  # read world-readable grant files; no shell, no home.
  users.users.grants-akc = {
    isSystemUser = true;
    group = "grants-akc";
    shell = "${pkgs.shadow}/bin/nologin";
    description = "runs the diag-grants sshd AuthorizedKeysCommands";
  };
  users.groups.grants-akc = { };

  # The query-only account: shell IS the command, so even a non-ssh local
  # login lands in it. sshd restrictions below remove forwarding entirely.
  users.users.grants-ro = {
    isSystemUser = true;
    group = "grants-ro";
    shell = "${scriptExe "grants-ro-command"}/bin/grants-ro-command";
    description = "answers callers' own diagnosis-grant status (read-only)";
  };
  users.groups.grants-ro = { };

  # Grants for yjpark are looked up by command (in addition to the static
  # authorized_keys file, which sshd still consults first). Match blocks:
  # first-match-wins in sshd, so the accept-any-keys command for grants-ro is
  # bound to the mesh address range; anything else about grants-ro (forced
  # command, no forwarding) applies to all sources.
  services.openssh.extraConfig = ''
    Match User grants-ro Address 100.127.0.0/16
      AuthorizedKeysCommand ${akcDir}/grants-ro-accept-akc %u %k
      AuthorizedKeysCommandUser grants-akc

    Match User grants-ro
      ForceCommand ${scriptExe "grants-ro-command"}/bin/grants-ro-command
      AllowAgentForwarding no
      AllowTcpForwarding no
      X11Forwarding no
      PermitTunnel no

    Match User yjpark
      AuthorizedKeysCommand ${akcDir}/yjpark-grants-akc %u
      AuthorizedKeysCommandUser grants-akc
  '';

  # host-diag-status (the kudo `host-diag` recipe) ssh'es to peers as
  # grants-ro; give yjpark a dedicated client identity for that. Never write
  # to ~/.ssh/id_ed25519: a bare `ssh-add` (fish's check-ssh-agent) picks that
  # default path up and shadows the user's real key. grants-ro accepts any
  # key from the mesh, so this identity is used for nothing else.
  system.activationScripts.yjparkDiagKey = {
    deps = [ "users" ];
    text = ''
      # Skip hosts without a yjpark user.
      id yjpark >/dev/null 2>&1 || exit 0
      key=/home/yjpark/.ssh/diag_query_ed25519
      if [ ! -f "$key" ]; then
        mkdir -p /home/yjpark/.ssh
        ${pkgs.openssh}/bin/ssh-keygen -t ed25519 -N "" \
          -f "$key" -C "yjpark-${config.networking.hostName}-diag-query"
      fi
      chown -R yjpark:${config.users.users.yjpark.group} /home/yjpark/.ssh
      chmod 700 /home/yjpark/.ssh
      chmod 600 "$key"
    '';
  };

  # Push the shared agent identity into agent containers: the diagnosis key
  # and a stamp naming this host (read by the starship incus badge, which
  # containers cannot derive themselves — the incus bridge gateway is
  # 10.100.0.1 on every host). Same pattern as kudo-hub-auth-push: only runs
  # on hosts that have the secret (pc, edger, hub) and quietly skips when the
  # container is not up.
  sops.secrets."yolo-diag.key" = lib.mkIf hasYoloDiagKey {
    sopsFile = self + "/nixos/hosts/${config.networking.hostName}/secrets/yolo-diag.key";
    format = "binary";
    key = "";
  };

  systemd.services.yolo-diag-key-push = lib.mkIf hasYoloDiagKey {
    description = "Push the agent diagnosis key and host stamp into agent containers";
    after = [ "incus.service" "sops-install-secrets.service" ];
    wants = [ "incus.service" ];
    wantedBy = [ "multi-user.target" ];
    restartTriggers = [ "${self}/nixos/hosts/${config.networking.hostName}/secrets/yolo-diag.key" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      Restart = "on-failure";
      RestartSec = 10;
    };
    script = ''
      ${pkgs.incus}/bin/incus info yolo >/dev/null 2>&1 || exit 0
      ${pkgs.incus}/bin/incus exec yolo -- mkdir -p /home/yj/.ssh
      ${pkgs.incus}/bin/incus exec yolo -- chown 1000:100 /home/yj/.ssh
      ${pkgs.incus}/bin/incus file push --uid 1000 --gid 100 --mode 0600 \
        ${config.sops.secrets."yolo-diag.key".path} yolo/home/yj/.ssh/yolo_diag
      printf '%s\n' '${config.networking.hostName}' | \
        ${pkgs.incus}/bin/incus file push - yolo/etc/incus-hostname
    '';
  };
}
