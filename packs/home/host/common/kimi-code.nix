{ flake, lib, pkgs, ... }: {
  # kimi-code follows nixpkgs (26.11), which dropped x86_64-darwin support.
  home.packages = lib.optionals (pkgs.stdenv.hostPlatform.system != "x86_64-darwin") [
    flake.inputs.kimi-code.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];
}
