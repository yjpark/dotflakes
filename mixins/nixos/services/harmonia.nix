# Signed Nix binary cache (nix-community/harmonia) on the Tailscale/Headscale
# mesh. Reachable on <host>.yjpark.headscale:5000 only: tailscale0 is in the
# firewall's trusted zone, so the WAN stays blocked. The signing key lives in
# secrets/harmonia.yaml and is handed to the service by systemd as a
# LoadCredential (root-owned 0400 is sufficient).
{ config, ... }:
{
  sops.secrets."harmonia_signing_key" = {
    sopsFile = ./secrets/harmonia.yaml;
    key = "signing_key";
    owner = "root";
    group = "root";
    mode = "0400";
  };

  services.harmonia.cache = {
    enable = true;
    settings = {
      bind = "[::]:5000";
      priority = 30;
    };
    signKeyPaths = [ config.sops.secrets."harmonia_signing_key".path ];
  };
}
