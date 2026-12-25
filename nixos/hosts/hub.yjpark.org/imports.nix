{ flake, ... }:

{
  imports = [
    flake.inputs.disko.nixosModules.disko
    (flake.inputs.self + /packs/nixos/host/zerotier/moon.nix)
    (flake.inputs.self + /packs/nixos/host/tailscale.nix)
    (flake.inputs.self + /mixins/nixos/services/diag-grants)
    (flake.inputs.self + /mixins/nixos/services/harmonia-client.nix)
    flake.inputs.sops-nix.nixosModules.sops
  ];
}
