{ lib, pkgs, ... }:
let
  # Ensure Apple's built-in "Dvorak" keyboard layout (ID 16300, not
  # "Dvorak - QWERTY ⌘" which is 16301) is enabled in com.apple.HIToolbox
  # without clobbering other input sources (e.g. Chinese IMEs).
  #
  # Uses `defaults export` / `defaults import` so cfprefsd stays in sync.
  # Only modifies preferences when Dvorak is not yet in AppleEnabledInputSources,
  # so re-running activation never steals focus from another active IME.
  # macOS may require logging out and back in (or selecting Dvorak once in the
  # menu bar) for TextInputMenuAgent to pick up a newly-added layout.
  ensureDvorak = pkgs.writeScript "ensure-macos-dvorak" ''
    #!${pkgs.python3}/bin/python3
    import plistlib
    import subprocess
    import sys

    DVORAK = {
        "InputSourceKind": "Keyboard Layout",
        "KeyboardLayout ID": 16300,
        "KeyboardLayout Name": "Dvorak",
    }

    res = subprocess.run(
        ["/usr/bin/defaults", "export", "com.apple.HIToolbox", "-"],
        capture_output=True,
    )
    data = plistlib.loads(res.stdout) if res.returncode == 0 and res.stdout else {}

    enabled = data.get("AppleEnabledInputSources")
    if not isinstance(enabled, list):
        enabled = []

    has_dvorak = any(
        isinstance(src, dict)
        and (
            src.get("KeyboardLayout ID") == 16300
            or src.get("KeyboardLayout Name") == "Dvorak"
        )
        for src in enabled
    )
    if has_dvorak:
        sys.exit(0)

    enabled.append(DVORAK)
    data["AppleEnabledInputSources"] = enabled
    data["AppleSelectedInputSources"] = [DVORAK]
    data["AppleCurrentKeyboardLayoutInputSourceID"] = "com.apple.keylayout.Dvorak"

    subprocess.run(
        ["/usr/bin/defaults", "import", "com.apple.HIToolbox", "-"],
        input=plistlib.dumps(data, fmt=plistlib.FMT_BINARY),
        check=True,
    )
    print(
        "enabled macOS Dvorak layout (com.apple.keylayout.Dvorak); "
        "log out/in if the menu bar does not switch immediately",
        file=sys.stderr,
    )
  '';
in
{
  home.activation.enableDvorakLayout = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ -x /usr/bin/defaults ]; then
      run ${ensureDvorak}
    fi
  '';
}
