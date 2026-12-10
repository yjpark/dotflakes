{ config, flake, lib, ... }:
{
  services.tailscale = {
    enable = true;
    openFirewall = true;
    authKeyFile = config.sops.secrets."headscale-bootstrap".path;
    extraUpFlags = [ "--login-server=https://headscale.yjpark.org" ];
  };

  sops.secrets."headscale-bootstrap" = {
    sopsFile = flake.inputs.self + /nixos/hosts/hub.yjpark.org/secrets/headscale-bootstrap.txt;
    format = "binary";
    key = "";
  };

  networking.firewall.trustedInterfaces = [ "tailscale0" ];

  services.firewalld = lib.mkIf config.services.firewalld.enable {
    services.tailscale.ports = [
      { port = 41641; protocol = "udp"; }
    ];
    zones.public.services = [ "tailscale" ];
    zones.trusted.sources = [
      { address = "100.127.0.0/16"; }
      { address = "fd7a:115c:a1e0::/48"; }
    ];
  };
}
