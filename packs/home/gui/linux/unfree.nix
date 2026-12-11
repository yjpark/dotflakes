{ ... }: {
  nixpkgs.config.allowUnfreePackages = [
    "discord"
    "discord-unwrapped"
    "microsoft-edge"
  ];
}
