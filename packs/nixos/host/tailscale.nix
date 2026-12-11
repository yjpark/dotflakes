{ config, flake, lib, pkgs, ... }:
let
  # Tailscale 1.106.4 from a pinned newer nixpkgs (bean flakes-bsnz):
  # 1.96.5 silently drops WireGuard handshakes from 1.106.x clients.
  tailscalePkg = (import flake.inputs.nixpkgs-tailscale {
    inherit (pkgs.stdenv.hostPlatform) system;
    config = { };
  }).tailscale;
in
{
  services.tailscale = {
    package = tailscalePkg;
    enable = true;
    openFirewall = true;
    authKeyFile = config.sops.secrets."headscale-bootstrap".path;
    extraUpFlags = [ "--login-server=https://headscale.yjpark.org" ];
  };

  sops.secrets."headscale-bootstrap" = {
    sopsFile = ../../../nixos/hosts/hub.yjpark.org/secrets/headscale-bootstrap.txt;
    format = "binary";
    key = "";
  };

  networking.firewall.trustedInterfaces = [ "tailscale0" ];

  # Masquerade incus container traffic exiting tailscale0 to the host's mesh
  # IP. Incus's ipv4.nat is not reliably present in nftables (and egress-proxy
  # otherwise hides missing NAT behind the host-local mihomo listener), so
  # direct container traffic to mesh peers arrived with source 10.100.0.x and
  # was dropped. With masquerade, a grant's from= scope sees the host's mesh
  # IP. Same-host container->host-mesh-IP hairpins still traverse lo and the
  # bridge input filter; test cross-host (e.g. container on edger -> p2).
  networking.nftables.tables.incus-tailscale-nat = {
    family = "ip";
    content = ''
      chain postrouting {
        type nat hook postrouting priority srcnat; policy accept;
        ip saddr 10.100.0.0/24 oifname "tailscale0" masquerade
      }
    '';
  };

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
