{ config, ... }:
{
  services.ncps = {
    enable = true;
    analytics.reporting.enable = false;

    cache = {
      hostName = "${config.networking.hostName}.yjpark.headscale";
      maxSize = "100G";
      signNarinfo = false;
      lru.schedule = "0 0 * * *";
      upstream = {
        urls = [
          "https://cache.nixos.org"
          "https://cache.numtide.com"
        ];
        publicKeys = [
          "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
          "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
        ];
      };
    };

    server.addr = ":8501";
  };
}
