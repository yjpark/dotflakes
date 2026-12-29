# RFC-0008 fleet management on macOS (sora, mbp): a standalone `moco-node`
# launchd user agent dialing the public hub over WSS, authenticated with the
# user's existing `~/.config/kudo/hub.key` (its trust entry grants
# `node,session,consumer`).
#
# moco's `homeModules.moco-node` only ships a `systemd.user.services` unit, so
# Darwin gets an explicit `launchd.user.agents.moco-node` instead. The agent
# creates its `~/.local/state/moco-node/jobs` state dir before exec.
{ config, flake, hostname, pkgs, ... }:
let
  # moco's tmp_namespace test reads /proc/self/status, which macOS lacks, so its
  # checkPhase fails on Darwin. Skip tests here until fixed upstream (edger-dev/moco).
  moco = flake.inputs.moco.packages.${pkgs.stdenv.hostPlatform.system}.moco.overrideAttrs (_: {
    doCheck = false;
  });
  userHome = "/Users/yjpark";
  configPath = pkgs.writeText "moco-node.styx" ''
    repos (
      { name "flakes", path "/Users/yjpark/.flakes", branch "main", auto_sync false }
    )
    nix {
      enabled true
      platform "darwin"
      flake_repo "/Users/yjpark/.flakes"
      auto_update false
    }
    job {
      enabled true
      state_dir "/Users/yjpark/.local/state/moco-node/jobs"
    }
    proxy_env {
      http_proxy "http://127.0.0.1:1102"
      https_proxy "http://127.0.0.1:1102"
      all_proxy "http://127.0.0.1:1102"
      no_proxy "localhost,127.0.0.1,::1,10.0.0.0/8,100.0.0.0/8,172.22.0.0/16,.yjpark.org,.yjpark.zerotier,.yjpark.headscale,.incus"
    }
  '';
in
{
  launchd.user.agents.moco-node = {
    serviceConfig = {
      Label = "org.nixos.moco-node";
      ProgramArguments = [
        "${pkgs.bash}/bin/bash"
        "-c"
        "mkdir -p ${userHome}/.local/state/moco-node/jobs && exec ${moco}/bin/moco-node"
      ];
      EnvironmentVariables = {
        NODE_ID = hostname;
        HUB_ADDR = "wss://hub.yjpark.org";
        HUB_PRIVATE_KEY_FILE = "${userHome}/.config/kudo/hub.key";
        MOCO_STATUS_INTERVAL_SECS = "60";
        MOCO_NODE_CONFIG = "${configPath}";
        PATH = "/etc/profiles/per-user/yjpark/bin:/run/current-system/sw/bin:/nix/var/nix/profiles/default/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin";
        HTTP_PROXY = "http://127.0.0.1:1102";
        HTTPS_PROXY = "http://127.0.0.1:1102";
        ALL_PROXY = "http://127.0.0.1:1102";
        NO_PROXY = "localhost,127.0.0.1,::1,10.0.0.0/8,100.0.0.0/8,172.22.0.0/16,.yjpark.org,.yjpark.zerotier,.yjpark.headscale,.incus";
      };
      RunAtLoad = true;
      KeepAlive = { SuccessfulExit = false; };
      StandardOutPath = "/tmp/moco-node.log";
      StandardErrorPath = "/tmp/moco-node.log";
    };
  };
}
