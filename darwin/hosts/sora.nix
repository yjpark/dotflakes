# sora (空, "sky") — Apple Silicon Mac mini (macOS 27.2.1; bean flakes-46vk).
{ ... }: {
  imports = [
    ../common.nix
    ../../mixins/darwin/clash.nix
    ../../mixins/darwin/fleet.nix
  ];
}
