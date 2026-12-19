{ flake, ... }:
let
  inherit (flake) inputs;
  inherit (inputs) self;
in
{
  imports = [
    (self + /nixos/hosts/g1/hardware-configuration.nix)
    (self + /nixos/hosts/g1/host.nix)
    (self + /packs/nixos/common)
    (self + /packs/nixos/host/boot/efi.nix)
    (self + /packs/nixos/host/boot/zfs.nix)
    (self + /packs/nixos/host/console.nix)
    (self + /packs/nixos/host/firewalld.nix)
    (self + /packs/nixos/host/ingress.nix)
    (self + /packs/nixos/host/openssh.nix)
    (self + /packs/nixos/host/region.nix)
    (self + /packs/nixos/host/tailscale.nix)
    (self + /packs/nixos/host/ncps-client.nix)
    (self + /packs/nixos/host/clash)
    (self + /packs/nixos/host/yjpark-user.nix)
    flake.inputs.sops-nix.nixosModules.sops
    (self + /mixins/nixos/lan/708)
    (self + /mixins/nixos/cn)
    (self + /mixins/nixos/versions/22.05.nix)
    (self + /mixins/nixos/zfs)
    (self + /mixins/nixos/settings/no-sleep.nix)
    (self + /mixins/nixos/services/ssh-reverse-hub.nix)
    (self + /mixins/nixos/services/diag-grants)
  ];
}
