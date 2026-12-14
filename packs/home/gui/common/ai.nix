{ flake
, pkgs
, ...
}:
let
  system = pkgs.stdenv.hostPlatform.system;
  # Antigravity 2.0 desktop: FHS build on Linux (niri/COSMIC hosts), .app on
  # macOS (sora/mbp; upstream Darwin GUI package is still experimental).
  # nixos-unstable dropped x86_64-darwin, so build mbp's package against the
  # 26.05 nixpkgs-darwin-intel pin via the antigravity overlay.
  antigravity =
    if system == "x86_64-darwin"
    then
      (import flake.inputs.nixpkgs-darwin-intel
        {
          inherit system;
          config.allowUnfree = true;
          overlays = [ flake.inputs.antigravity.overlays.default ];
        }).google-antigravity
    else flake.inputs.antigravity.packages.${system}.default;
in
{
  home.packages = [ antigravity ];
  kudoMcp.enable = true;
}
