{ ... }:
{
  services.headscale = {
    enable = true;
    address = "127.0.0.1";
    port = 8080;
    settings = {
      server_url = "https://headscale.yjpark.org";
      metrics_listen_addr = "127.0.0.1:9090";
      grpc_listen_addr = "127.0.0.1:50443";

      prefixes = {
        v4 = "100.127.0.0/16";
        v6 = "fd7a:115c:a1e0::/48";
        allocation = "sequential";
      };

      derp = {
        urls = [ ];
        paths = [ ];
        auto_update_enabled = false;
        server = {
          enabled = true;
          region_id = 999;
          region_code = "yjpark-cn";
          region_name = "YJPark Alibaba Shanghai";
          verify_clients = true;
          stun_listen_addr = "0.0.0.0:3478";
          ipv4 = "47.104.160.83";
        };
      };

      dns = {
        magic_dns = true;
        base_domain = "yjpark.headscale";
        override_local_dns = false;
      };

      logtail.enabled = false;
    };
  };

  services.caddy.virtualHosts."headscale.yjpark.org".extraConfig = ''
    reverse_proxy 127.0.0.1:8080
  '';

  networking.firewall.allowedUDPPorts = [ 3478 ];
}
