{ flake, ... }:

{
  imports = [
    flake.inputs.disko.nixosModules.disko
    (flake.inputs.self + /packs/nixos/host/zerotier/moon.nix)
    (flake.inputs.self + /packs/nixos/host/tailscale.nix)
    flake.inputs.sops-nix.nixosModules.sops
  ];
}
