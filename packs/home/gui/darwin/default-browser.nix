{ lib, pkgs, ... }: {
  # Make Google Chrome (gui/common/gui.nix) the default HTTP/HTTPS handler.
  # defaultbrowser is idempotent once Chrome is selected. Runs after copyApps
  # so Chrome.app is in ~/Applications/Home Manager Apps (macOS 27 may still
  # require confirming a default-browser change in System Settings).
  home.activation.setDefaultBrowser = lib.hm.dag.entryAfter [ "installPackages" "copyApps" ] ''
    if [ -d "$HOME/Applications/Home Manager Apps/Google Chrome.app" ] || [ -e "$HOME/.nix-profile/Applications/Google Chrome.app" ] || [ -e /etc/profiles/per-user/"$USER"/Applications/"Google Chrome.app" ]; then
      run ${pkgs.defaultbrowser}/bin/defaultbrowser chrome || true
    fi
  '';
}
