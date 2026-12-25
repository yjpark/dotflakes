{ flake, ... }:
let
  inherit (flake) inputs;
  inherit (inputs) self;
in
{
  imports = [
    (self + /packs/nixos/host)
    (self + /packs/nixos/gui)
    flake.inputs.sops-nix.nixosModules.sops
    (self + /mixins/nixos/versions/22.05.nix)
    (self + /mixins/nixos/lan/401)
    (self + /mixins/nixos/cn)
    (self + /mixins/nixos/services/ncps.nix)
    (self + /mixins/nixos/services/harmonia.nix)
    (self + /mixins/nixos/services/harmonia-client.nix)
    (self + /mixins/nixos/services/airplay.nix)
    (self + /mixins/nixos/services/incus-ingress)
    (self + /mixins/nixos/services/kudo-hub.nix)
    (self + /mixins/nixos/services/hub-console.nix)
    (self + /mixins/nixos/services/ssh-reverse-hub.nix)
    (self + /mixins/nixos/services/diag-grants)
    (self + /mixins/nixos/services/kudo-r2.nix)
    (self + /mixins/nixos/services/onecli)
    (self + /mixins/nixos/services/bifrost.nix)
    (self + /mixins/nixos/services/incus-shared-store)
    (self + /mixins/nixos/services/monitoring)
    (self + /mixins/nixos/settings/no-sleep.nix)
  ];
}
