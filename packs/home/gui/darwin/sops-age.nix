# Make `sops` find the age identity on macOS.
#
# Everything in this repo keeps the age key at ~/.config/sops/age/keys.txt —
# packs/home/host/common/scripts/misc/age-decrypt-host-ssh-key-for-sops.bash
# writes it there, pnote/seal read it, and on Linux that IS sops' default
# ($XDG_CONFIG_HOME/sops/age/keys.txt).
#
# On macOS it is not: sops resolves the default via Go's os.UserConfigDir(),
# which returns ~/Library/Application Support. So a bare `sops -d` / `sops
# updatekeys` on the Mac fails with "identity did not match any of the
# recipients ... Did not find keys in locations SOPS_AGE_KEY_FILE, ..." even
# though the right key is sitting in ~/.config.
#
# An out-of-store symlink rather than SOPS_AGE_KEY_FILE, because the env var
# only reaches processes that inherited a login shell — GUI editors, launchd
# jobs and anything sops is invoked from as a subprocess would still miss it.
# The link target is deliberately not managed by nix: keys.txt is a private
# key, generated imperatively and never committed.
{ config, ... }:
{
  home.file."Library/Application Support/sops/age/keys.txt".source =
    config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/.config/sops/age/keys.txt";
}
