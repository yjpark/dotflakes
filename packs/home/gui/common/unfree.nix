{ ... }: {
  nixpkgs.config.allowUnfreePackages = [
    "google-chrome"
    "obsidian"
  ];
}
