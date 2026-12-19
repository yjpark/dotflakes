{ lib, ... }:
{
  nix.settings.substituters = lib.mkBefore [
    "http://edger.yjpark.headscale:8501"
    "http://pc.yjpark.headscale:8501"
  ];
}
