# RFC-0008 fleet management on the public hub: a standalone `moco-node` serving
# this host, and `hub-console` behind Authelia/Caddy at https://fleet.yjpark.org.
#
# `moco-node` reuses the hub's own SOPS `hub.key` (its trust entry now grants
# `peer,node,consumer`), so no new SOPS key is needed.
{ flake, config, pkgs, ... }:
{
  imports = [
    flake.inputs.moco.nixosModules.moco-node
    flake.inputs.tsui.nixosModules.hub-console
  ];

  services.moco-node = {
    enable = true;
    nodeId = "hub";
    hubAddr = "127.0.0.1:15400";
    privateKeyFile = config.sops.secrets."hub.key".path;
    environmentFile = [ config.sops.secrets."hub.env".path ];
    statusIntervalSecs = 60;
    configText = ''
      nix {
        enabled true
        require_external_confirm true
        rollback_timeout_secs 300
      }
      job {
        enabled true
        state_dir "/var/lib/moco-node/jobs"
      }
    '';
  };

  # moco-nix / moco-job shell out to these binaries by bare name.
  systemd.services.moco-node.after = [ "hub.service" ];
  systemd.services.moco-node.path = [
    pkgs.git
    pkgs.nix
    config.system.build.nixos-rebuild
    pkgs.systemd
  ];

  services.hub-console = {
    enable = true;
    hubAddr = "127.0.0.1:15400";
    listenAddr = "127.0.0.1:8090";
    environmentFile = [ config.sops.secrets."hub.env".path ];
  };

  # The console reads HUB_AUTH_TOKEN from hub.env; systemd loads EnvironmentFile
  # as root before dropping to User = "hub-console".
  systemd.services.hub-console.after = [ "hub.service" ];
}
