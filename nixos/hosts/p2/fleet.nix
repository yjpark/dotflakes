# RFC-0008 fleet management on p2: a standalone `moco-node` dialing the public
# hub over WSS, authenticated with this host's own SOPS `hub.key` (its trust
# entry grants `node,consumer`). No kudo dependency.
{ flake, config, pkgs, ... }:
{
  imports = [
    flake.inputs.moco.nixosModules.moco-node
  ];

  services.moco-node = {
    enable = true;
    user = "yjpark";
    group = "users";
    nodeId = "p2";
    hubAddr = "wss://hub.yjpark.org";
    privateKeyFile = config.sops.secrets."hub.key".path;
    statusIntervalSecs = 60;
    configText = ''
      repos (
        { name "flakes", path "/home/yjpark/.flakes", branch "main", auto_sync false }
      )
      nix {
        enabled true
        flake_repo "/home/yjpark/.flakes"
        auto_update false
        require_external_confirm true
        rollback_timeout_secs 300
      }
      job {
        enabled true
        state_dir "/home/yjpark/.local/state/moco-node/jobs"
      }
      proxy_env {
        http_proxy "http://127.0.0.1:21102"
        https_proxy "http://127.0.0.1:21102"
        all_proxy "http://127.0.0.1:21102"
        no_proxy "localhost,127.0.0.1,::1,10.0.0.0/8,100.0.0.0/8,172.22.0.0/16,.yjpark.org,.yjpark.zerotier,.yjpark.headscale,.incus"
      }
    '';
  };

  sops.secrets."hub.key" = {
    sopsFile = ./secrets/hub.key;
    format = "binary";
    key = "";
    owner = "yjpark";
  };

  sops.secrets."hub.env" = {
    sopsFile = ../hub.yjpark.org/secrets/hub.env.txt;
    format = "dotenv";
    key = "";
  };

  # moco-nix / moco-job shell out to these binaries by bare name; /run/wrappers
  # provides the setuid `sudo` wrapper used by moco-nix for privileged system
  # switch/rollback commands while keeping repo git and nix builds unprivileged.
  systemd.services.moco-node.path = [
    "/run/wrappers"
    pkgs.git
    pkgs.nix
    config.system.build.nixos-rebuild
    pkgs.systemd
  ];
}
