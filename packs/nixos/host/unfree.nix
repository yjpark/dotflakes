{ ... }: {
  nixpkgs.config.allowUnfreePackages = [
    "displaylink"
    "vim-plugin-AnsiEsc"
  ];
}
