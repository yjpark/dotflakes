# sora (空, "sky") — Apple Silicon Mac mini (macOS 27.2.1; bean flakes-46vk).
{ flake, hmExtraSpecialArgs, ... }:
let
  inherit (flake) inputs;
in
{
  imports = [
    (inputs.self + /packs/darwin)
    inputs.home-manager.darwinModules.home-manager
  ];

  networking.hostName = "sora";
  networking.localHostName = "sora";
  networking.computerName = "sora";

  system.stateVersion = 7;
  system.primaryUser = "yjpark";
  users.users.yjpark = {
    name = "yjpark";
    home = "/Users/yjpark";
  };

  # Transition from standalone Home Manager to nix-darwin-managed Home Manager.
  home-manager = {
    useGlobalPkgs = false;
    useUserPackages = true;
    backupFileExtension = "hm-backup";
    extraSpecialArgs = hmExtraSpecialArgs;
    users.yjpark = import (inputs.self + /home/yjpark.nix);
  };
}
