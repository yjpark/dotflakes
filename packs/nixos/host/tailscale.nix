{ config, lib, ... }:
{
  services.tailscale = {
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

  # Populate /etc/hosts with mesh headscale FQDNs so fish ssh/scp/diag
  # completion works even when MagicDNS DNS is unreachable (bean flakes-oq9y).
  networking.extraHosts = ''
    100.127.0.1   hub.yjpark.headscale
    100.127.0.2   edger.yjpark.headscale
    100.127.0.3   a13.yjpark.headscale
    100.127.0.4   p2.yjpark.headscale
    100.127.0.5   mbp.yjpark.headscale
    100.127.0.6   sora.yjpark.headscale
    100.127.0.7   pc.yjpark.headscale
    100.127.0.8   g1.yjpark.headscale
  '';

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
