{ config, flake, pkgs, lib, ... }:
# macOS Clash setup (opt-in per Darwin host enrolled in .sops.yaml):
#   1. ClashX Meta config (~/.config/clash.meta/config.yaml) serving
#      mixed 1100 / socks 1101 / http 1102 / controller 127.0.0.1:1109.
#   2. Headless mihomo LaunchDaemon serving 21100 / 21101 / 21102 / 0.0.0.0:21109
#      with metacubexd web UI, matching packs/nixos/host/clash/default.nix for
#      backup and remote access over LAN / Headscale.
let
  primaryUser = config.system.primaryUser;
  userHome = config.users.users.${primaryUser}.home;
  clashxDir = "${userHome}/.config/clash.meta";
  stateDir = "/var/lib/mihomo";

  clashxPorts = {
    mixed = 1100;
    socks = 1101;
    http = 1102;
    controller = 1109;
  };

  mihomoPorts = {
    mixed = 21100;
    socks = 21101;
    http = 21102;
    controller = 21109;
  };

  providers = {
    shadowsocks = "Shadowsocks";
    okcloud = "OKCloud";
  };

  secretName = provider: "clash-provider-${provider}";

  geoip = "${pkgs.v2ray-geoip}/share/v2ray/geoip-only-cn-private.dat";

  webui = pkgs.runCommand "metacubexd-same-origin" { } ''
    cp -r ${pkgs.metacubexd} $out
    chmod u+w $out
    rm $out/config.js
    cat > $out/config.js <<'JS'
    window.__METACUBEXD_CONFIG__ = {
      defaultBackendURL: window.location.origin,
    }
    JS
  '';

  providerYaml = lib.concatStringsSep "\n" (lib.mapAttrsToList
    (provider: _: lib.concatStringsSep "\n" [
      "  ${provider}:"
      "    type: http"
      "    url: ${config.sops.placeholder.${secretName provider}}"
      "    interval: 3600"
      "    path: ./${provider}.yaml"
      "    health-check:"
      "      enable: true"
      "      interval: 600"
      "      url: http://www.gstatic.com/generate_204"
    ])
    providers);

  groupYaml = lib.concatStringsSep "\n" (
    [
      "  - name: Proxy"
      "    type: select"
      "    proxies:"
      "      - Shadowsocks"
      "      - OKCloud"
    ]
    ++ lib.mapAttrsToList
      (provider: group: lib.concatStringsSep "\n" [
        "  - name: ${group}"
        "    type: select"
        "    use:"
        "      - ${provider}"
      ])
      providers
  );

  rulesYaml = lib.concatMapStringsSep "\n" (rule: "  - ${rule}") [
    "IP-CIDR,127.0.0.0/8,DIRECT"
    "IP-CIDR,172.16.0.0/12,DIRECT"
    "IP-CIDR,192.168.0.0/16,DIRECT"
    "IP-CIDR,10.0.0.0/8,DIRECT"
    "IP-CIDR,100.0.0.0/8,DIRECT"
    "IP-CIDR,17.0.0.0/8,DIRECT"
    "DOMAIN-SUFFIX,local,DIRECT"
    "DOMAIN-SUFFIX,.cn,DIRECT"
    "GEOIP,CN,DIRECT"
    "DOMAIN-SUFFIX,gstatic.com,Proxy"
    "DOMAIN-SUFFIX,googleapis.com,Proxy"
    "MATCH,Proxy"
  ];

  mkClashConfig = { ports, allowLan, controllerHost, extraListeners ? "" }: ''
    mixed-port: ${toString ports.mixed}
    socks-port: ${toString ports.socks}
    port: ${toString ports.http}
    allow-lan: ${if allowLan then "true" else "false"}
    mode: rule
    log-level: warning
    external-controller: ${controllerHost}:${toString ports.controller}
    ${extraListeners}
    geodata-mode: true
    geo-auto-update: false

    proxy-providers:
    ${providerYaml}

    proxy-groups:
    ${groupYaml}

    rules:
    ${rulesYaml}
  '';
in
{
  imports = [
    flake.inputs.sops-nix.darwinModules.sops
  ];

  # All repo secrets use age (derived from /etc/ssh/ssh_host_ed25519_key);
  # disable gpg ssh-key import to avoid pulling gnupg into activation.
  sops.gnupg.sshKeyPaths = [ ];

  sops.secrets = lib.genAttrs
    (map secretName (lib.attrNames providers))
    (_: { sopsFile = ../../packs/nixos/host/clash/secrets/clash.yaml; });

  sops.templates."mihomo.yaml" = {
    owner = "root";
    group = "wheel";
    mode = "0400";
    content = mkClashConfig {
      ports = mihomoPorts;
      allowLan = true;
      controllerHost = "0.0.0.0";
    };
  };

  sops.templates."clashx-meta.yaml" = {
    path = "${clashxDir}/config.yaml";
    owner = primaryUser;
    group = "staff";
    mode = "0600";
    content = mkClashConfig {
      ports = clashxPorts;
      allowLan = false;
      controllerHost = "127.0.0.1";
      # ClashX Meta zeroes out top-level `port` and `socks-port` whenever
      # `mixed-port` is set; declare explicit mihomo listeners so 1101 (socks)
      # and 1102 (http/https) remain served alongside mixed 1100.
      extraListeners = ''
        listeners:
          - name: socks-in
            type: socks
            port: ${toString clashxPorts.socks}
            listen: 127.0.0.1
          - name: http-in
            type: http
            port: ${toString clashxPorts.http}
            listen: 127.0.0.1
      '';
    };
  };

  # Ensure ~/.config/clash.meta exists and has geoip.dat before sops-nix
  # writes config.yaml during postActivation.
  system.activationScripts.preActivation.text = lib.mkAfter ''
    mkdir -p ${lib.escapeShellArg clashxDir}
    ${pkgs.coreutils}/bin/install -m0644 ${geoip} ${lib.escapeShellArg "${clashxDir}/geoip.dat"}
    chown ${lib.escapeShellArg "${primaryUser}:staff"} ${lib.escapeShellArg clashxDir} ${lib.escapeShellArg "${clashxDir}/geoip.dat"}
  '';

  # Restart mihomo after sops-install-secrets (which runs at default mkAfter
  # priority 1500 in postActivation) so updated rendered configs take effect.
  system.activationScripts.postActivation.text = lib.mkOrder 2000 ''
    /bin/launchctl kickstart -k system/org.nixos.mihomo 2>/dev/null || true
  '';

  launchd.daemons.mihomo = {
    script = ''
      mkdir -p ${stateDir}
      ${pkgs.coreutils}/bin/install -m0644 ${geoip} ${stateDir}/geoip.dat
      for _ in $(seq 1 30); do
        [ -s ${config.sops.templates."mihomo.yaml".path} ] && break
        sleep 1
      done
      exec ${pkgs.mihomo}/bin/mihomo -d ${stateDir} -f ${config.sops.templates."mihomo.yaml".path} -ext-ui ${webui}
    '';
    serviceConfig = {
      RunAtLoad = true;
      KeepAlive = true;
      StandardOutPath = "/var/log/mihomo.log";
      StandardErrorPath = "/var/log/mihomo.log";
    };
  };
}
