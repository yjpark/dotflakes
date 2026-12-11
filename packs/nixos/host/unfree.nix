{ ... }: {
  nixpkgs.config.allowUnfreePackages = [
    "vim-plugin-AnsiEsc"
  ];
}
