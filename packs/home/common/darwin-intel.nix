# Intel Macs pin nixpkgs to 26.05 (last release supporting x86_64-darwin) while
# home-manager and nixvim track unstable; silence the resulting version-skew checks.
{ lib, pkgs, ... }:
lib.mkIf (pkgs.stdenv.hostPlatform.system == "x86_64-darwin") {
  home.enableNixpkgsReleaseCheck = false;
  programs.nixvim.version.enableNixpkgsReleaseCheck = false;
}
