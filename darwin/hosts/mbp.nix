# mbp — Intel MacBook Pro (macOS 15.8.3; bean flakes-8u32).
# Evaluated with nix-darwin-26.05 + nixos-26.05 (26.11 dropped x86_64-darwin).
{ ... }: {
  imports = [
    ../common.nix
    ../../mixins/darwin/fleet.nix
  ];
}
