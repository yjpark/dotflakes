# Explicit nix-darwin configurations (macOS system + integrated Home Manager)
{ inputs, flakeInputs, ... }:
{
  flake.darwinConfigurations.sora = inputs.nix-darwin.lib.darwinSystem {
    specialArgs = {
      flake = { inputs = flakeInputs; };
      hmExtraSpecialArgs = {
        flake = { inputs = flakeInputs; };
        currentSystem = "aarch64-darwin";
      };
    };
    system = "aarch64-darwin";
    modules = [ (inputs.self + /darwin/hosts/sora.nix) ];
  };
}
