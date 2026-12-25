{ config, lib, ... }:
let
  # Hosts serving the signed cache; a host doesn't substitute from itself.
  peers = lib.filter (h: h != config.networking.hostName) [ "edger" "pc" ];
in
{
  nix.settings.extra-substituters = map (h: "http://${h}.yjpark.headscale:5000") peers;
  nix.settings.extra-trusted-public-keys = [
    "harmonia.yjpark.org-1:wagsrhPejP6msymHDpmHO8SyD2/0t6AJoDc2+xlWvSA="
  ];
  nix.settings.connect-timeout = lib.mkDefault 5;
  nix.settings.fallback = lib.mkDefault true;
}
