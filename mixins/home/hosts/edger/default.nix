{ config, flake, pkgs, ... }: {
  imports = [
    (flake.inputs.self + /mixins/home/settings/kudo-node.nix)
    (flake.inputs.self + /mixins/home/settings/host-diag-recipe.nix)
  ];

  services.kudo-node.environment.KUDO_INTAKE_TARGETS =
    "kudo=${config.home.homeDirectory}/intake/kudo";

  # RFC-0008 embedded fleet: repo-0 (the flakes checkout), nix-0 (NixOS), and
  # incus-0 (yolo -> edger::yolo) mounted on this kudo-node.
  services.kudo-node.environment.KUDO_FLEET_CONFIG =
    "${pkgs.writeText "kudo-fleet-edger.styx" ''
      status_interval_secs 60
      repos (
        { name "flakes", path "${config.home.homeDirectory}/.flakes", branch "main", auto_sync false }
      )
      nix {
        enabled true
        flake_repo "${config.home.homeDirectory}/.flakes"
        auto_update false
      }
      incus {
        enabled true
        self_node_ids { yolo "edger::yolo" }
      }
      proxy_env {
        http_proxy "http://127.0.0.1:21102"
        https_proxy "http://127.0.0.1:21102"
        all_proxy "http://127.0.0.1:21102"
        no_proxy "localhost,127.0.0.1,::1,10.0.0.0/8,100.0.0.0/8,172.22.0.0/16,.yjpark.org,.yjpark.zerotier,.yjpark.headscale,.incus"
      }
    ''}";

  me.monitoringHub = "edger.yjpark.zerotier";
  me.niri.extraConfig = builtins.readFile ./niri.extras.kdl;
}
