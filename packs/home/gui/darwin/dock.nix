{ lib, pkgs, ... }: {
  # Apps pinned to the Dock while linkApps was active stored their resolved
  # /nix/store/<hash>-... path and stayed on the old version after upgrades.
  # Re-point any store-pinned Dock app to the stable copyApps directory so
  # future upgrades replace the app in place at the same path.
  home.activation.relinkDockApps = lib.hm.dag.entryAfter [ "copyApps" ] ''
    if [ -d "$HOME/Applications/Home Manager Apps" ] && [ -f "$HOME/Library/Preferences/com.apple.dock.plist" ]; then
      dockutil=${pkgs.dockutil}/bin/dockutil
      changed=0
      while IFS=$'\t' read -r label url section _rest; do
        if [ "$section" = "persistentApps" ] && [[ "$url" == file:///nix/store/* ]]; then
          app="$HOME/Applications/Home Manager Apps/$label.app"
          if [ -d "$app" ]; then
            echo "relinking Dock item $label -> $app" >&2
            run "$dockutil" --add "$app" --replacing "$label" --no-restart >/dev/null && changed=1
          fi
        fi
      done < <("$dockutil" --list 2>/dev/null || true)
      if [ "$changed" -eq 1 ]; then
        run /usr/bin/killall Dock || true
      fi
    fi
  '';
}
