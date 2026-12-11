{ ... }: {
  nixpkgs.config.allowUnfreePackages = [
    "claude-code"
    "vim-plugin-AnsiEsc"
  ];
}
