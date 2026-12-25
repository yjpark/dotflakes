{ lib, ... }:

{
  networking = {
    # Alibaba VPC DNS (100.100.2.136/138) lies inside 100.64.0.0/10 (CGNAT) and
    # collides with tailscaled/headscale routing, breaking outbound DNS (including
    # Caddy ACME). Use Alibaba Public DNS + Cloudflare outside CGNAT instead.
    nameservers = [ "223.5.5.5" "223.6.6.6" "1.1.1.1" ];
    defaultGateway = "172.27.143.253";
    useDHCP = false;
    dhcpcd.enable = false;
    usePredictableInterfaceNames = lib.mkForce false;

    interfaces.eth0 = {
      useDHCP = false;
      ipv4.addresses = [
        {
          address = "172.27.128.6";
          prefixLength = 20;
        }
      ];
      ipv4.routes = [
        {
          address = "172.27.143.253";
          prefixLength = 32;
        }
      ];
    };
  };

  services.udev.extraRules = ''
    ATTR{address}=="00:16:3e:0c:4d:d8", NAME="eth0"
  '';
}
