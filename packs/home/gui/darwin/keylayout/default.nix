{ lib, ... }:
let
  src = ./Dvorak_fixed.keylayout;
in
{
  # Install the custom Ukelele "Dvorak fixed" layout (id -8044) as a regular
  # file copy under ~/Library/Keyboard Layouts/ rather than a home.file symlink:
  # macOS HIToolbox / TextInputMenuAgent ignores symlinks when scanning for
  # .keylayout files, and /nix/store is not mounted at early login.
  #
  # After the first install, log out and back in (or reboot) so macOS indexes
  # the layout, then add "Dvorak fixed" under System Settings -> Keyboard ->
  # Text Input -> Input Sources -> Edit -> + -> Others.
  home.activation.installDvorakFixedKeylayout = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    dest_dir="$HOME/Library/Keyboard Layouts"
    dest="$dest_dir/Dvorak_fixed.keylayout"
    if [ -L "$dest" ] || ! cmp -s ${src} "$dest" 2>/dev/null; then
      run /bin/mkdir -p "$dest_dir"
      run /bin/rm -f "$dest"
      run /usr/bin/install -m 0644 ${src} "$dest"
    fi
  '';
}
