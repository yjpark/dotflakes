{ flake
, pkgs
, ...
}:
let
  inherit (flake) inputs;
  imports = inputs.autowire.gatherImports ./.;
in
{
  imports = [
    inputs.nixvim.homeModules.nixvim
  ];
  programs.nixvim = {
    enable = true;
    imports = imports;
    # Reuse the host pkgs (inherits allowUnfreePackages; nixvim >= 2026 defaults to false).
    nixpkgs.useGlobalPackages = true;
    viAlias = true;
    vimAlias = true;
    defaultEditor = true;
  };
}
