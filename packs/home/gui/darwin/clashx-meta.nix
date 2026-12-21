{ pkgs, ... }:
# ClashX Meta — native macOS menu-bar client for mihomo (Clash.Meta).
# Upstream ships a universal (arm64 + x86_64) .app zip; unpack it untouched
# (dontFixup preserves _CodeSignature) into $out/Applications so Home Manager's
# copyApps installs it to ~/Applications/Home Manager Apps/ClashX Meta.app.
let
  version = "1.4.48";
  clashxMeta = pkgs.stdenvNoCC.mkDerivation {
    pname = "clashx-meta";
    inherit version;

    src = pkgs.fetchurl {
      url = "https://github.com/MetaCubeX/ClashX.Meta/releases/download/v${version}/ClashX.Meta.zip";
      hash = "sha256-U7g4RCNQeqMF2UEdwmQ8Dl7wLaRC/5fTB2AjQTAeyhI=";
    };

    nativeBuildInputs = [ pkgs.unzip ];
    dontUnpack = true;
    dontFixup = true;

    installPhase = ''
      mkdir -p "$out/Applications"
      unzip -q "$src" -d "$out/Applications"
    '';

    meta = {
      description = "Native macOS menu-bar client for mihomo (Clash.Meta)";
      homepage = "https://github.com/MetaCubeX/ClashX.Meta";
      platforms = pkgs.lib.platforms.darwin;
    };
  };
in
{
  home.packages = [ clashxMeta ];
}
