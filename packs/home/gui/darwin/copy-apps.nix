{ ... }: {
  # Copy Home Manager .app bundles into ~/Applications/Home Manager Apps as
  # real directories instead of /nix/store symlinks so Spotlight indexes them
  # (copyApps defaults to false while home.stateVersion is 25.05).
  targets.darwin.copyApps.enable = true;
  targets.darwin.linkApps.enable = false;
}
