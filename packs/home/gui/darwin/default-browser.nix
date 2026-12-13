{ lib, pkgs, ... }: {
  # Make Google Chrome (gui/common/gui.nix) the default HTTP/HTTPS handler.
  # defaultbrowser is idempotent once Chrome is selected.
  home.activation.setDefaultBrowser = lib.hm.dag.entryAfter [ "installPackages" ] ''
    if [ -e "$HOME/.nix-profile/Applications/Google Chrome.app" ] || [ -e /etc/profiles/per-user/"$USER"/Applications/"Google Chrome.app" ]; then
      run ${pkgs.defaultbrowser}/bin/defaultbrowser chrome || true
    fi
  '';
}
