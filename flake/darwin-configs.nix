# Explicit nix-darwin configurations (macOS system + integrated Home Manager)
{ inputs, flakeInputs, ... }:
let
  mkDarwinHost = { system, darwin, hostname }:
    darwin.lib.darwinSystem {
      specialArgs = {
        flake = { inputs = flakeInputs; };
        hmExtraSpecialArgs = {
          flake = { inputs = flakeInputs; };
          currentSystem = system;
        };
        inherit hostname;
      };
      inherit system;
      modules = [ (inputs.self + /darwin/hosts/${hostname}.nix) ];
    };
in
{
  flake.darwinConfigurations = {
    sora = mkDarwinHost {
      system = "aarch64-darwin";
      darwin = inputs.nix-darwin;
      hostname = "sora";
    };
    # Intel MBP uses the 26.05 nix-darwin/nixpkgs pair (26.11 dropped x86_64-darwin).
    mbp = mkDarwinHost {
      system = "x86_64-darwin";
      darwin = inputs.nix-darwin-intel;
      hostname = "mbp";
    };
  };
}
