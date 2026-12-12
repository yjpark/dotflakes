# Shared nix-darwin host configuration (system + integrated Home Manager).
{ flake, hmExtraSpecialArgs, hostname, ... }:
let
  inherit (flake) inputs;
in
{
  imports = [
    (inputs.self + /packs/darwin)
    inputs.home-manager.darwinModules.home-manager
  ];

  networking.hostName = hostname;
  networking.localHostName = hostname;
  networking.computerName = hostname;

  system.stateVersion = 7;
  system.primaryUser = "yjpark";
  users.users.yjpark = {
    name = "yjpark";
    home = "/Users/yjpark";
  };

  home-manager = {
    useGlobalPkgs = false;
    useUserPackages = true;
    backupFileExtension = "hm-backup";
    extraSpecialArgs = hmExtraSpecialArgs;
    users.yjpark = import (inputs.self + /home/yjpark.nix);
  };
}
