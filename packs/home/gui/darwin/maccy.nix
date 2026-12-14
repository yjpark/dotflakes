{ pkgs, ... }:
# Maccy — clipboard history for macOS. Replaces the CopyQ setup that used to live
# on this machine and rotted: CopyQ was hand-installed into /Applications (nixpkgs'
# `copyq` is linux-only, so it could never be declared here), and its only trace in
# this repo was a `codesign --force --deep --sign -` helper, needed because a broken
# signature makes macOS drop the app's Accessibility grants. That helper was lost in
# the 2026-03-06 "Reset to upstream" and never came back — see bean flakes-yyox for
# the Linux half of the story (CopyQ → cliphist there; unrelated to this file).
#
# Maccy avoids that whole class of problem: it reads the pasteboard directly, so the
# clipboard *history* needs NO Accessibility grant. Only the optional "paste
# automatically" feature does — leave it off and the nix store path changing on every
# version bump costs nothing. (Contrast kanata, where the grants are pinned to the
# executable path and so it deliberately installs to /usr/local/bin.)
#
# `meta.platforms` is `["aarch64-darwin"]` only; this pack sits in gui/darwin, which is
# imported only on *-darwin systems, so it never reaches the linux profiles.
let
  maccyApp = "${pkgs.maccy}/Applications/Maccy.app";
in
{
  home.packages = [ pkgs.maccy ];

  # Discoverability only. launchd (below) execs the binary directly, so nothing
  # depends on this — it just makes the app launchable by hand and gives Spotlight
  # something to find. Note this is a *symlink* into the store, not a Finder alias
  # (which is what mac-app-util would make); Spotlight indexing of symlinked bundles
  # is unreliable, so treat the menu-bar icon and the hotkey as the real entry points.
  home.file."Applications/Maccy.app".source = maccyApp;

  launchd.agents.maccy = {
    enable = true;
    config = {
      Label = "org.nixos.home.maccy";
      # Exec the bundle's binary rather than `open -a`: that keeps launchd as the
      # supervisor (so KeepAlive works) and avoids depending on LaunchServices
      # having registered the symlinked bundle at all. The app is LSUIElement=true,
      # so it comes up as a menu-bar item with no dock icon.
      ProgramArguments = [ "${maccyApp}/Contents/MacOS/Maccy" ];
      RunAtLoad = true;
      # Restart on a crash, but NOT on a clean exit — otherwise "Quit Maccy" from the
      # menu would relaunch it instantly and there'd be no way to turn it off. A
      # clipboard watcher that is silently dead still loses history, hence not just
      # RunAtLoad.
      KeepAlive = { SuccessfulExit = false; };
      StandardErrorPath = "/tmp/maccy.log";
    };
  };
}
