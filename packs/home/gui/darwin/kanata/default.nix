{ pkgs, lib, config, ... }:
let
  # `kanata-with-cmd` (not plain `kanata`) — the quick-switcher bindings use the
  # `cmd` action to activate applications, which upstream gates behind a
  # compile-time feature flag.
  #
  # nixpkgs currently pins 1.11.0. 1.12.0 is worth picking up on the next
  # `mise run flake-update`: it adds `--macos-request-permissions` (see the
  # `permissions` subcommand below), recovers from DriverKit restarts instead of
  # going deaf, and reports macOS permission failures in a way you can act on.
  # Both versions want the same driver (Karabiner DriverKit 6.2.0).
  kanata = pkgs.kanata-with-cmd;

  # The copy installed to /usr/local/bin must not reference /nix/store: launchd
  # starts the daemon before /nix is mounted at boot (dyld "Library missing"),
  # and nothing roots the store path once copied, so a GC
  # would break it for good. Rust links libiconv on Darwin by default, but
  # kanata imports no symbols from it, so pointing the load command at the
  # system copy is safe. The rewrite invalidates the ad-hoc signature, which
  # arm64 refuses to run without, hence the re-sign.
  kanataPortable = pkgs.runCommand "kanata-portable"
    {
      nativeBuildInputs = [ pkgs.darwin.cctools pkgs.darwin.sigtool ];
    } ''
    mkdir -p $out/bin
    cp ${kanata}/bin/kanata $out/bin/kanata
    chmod u+w $out/bin/kanata
    for lib in $(otool -L $out/bin/kanata | awk '/\/nix\/store\/.*libiconv/ { print $1 }'); do
      install_name_tool -change "$lib" /usr/lib/libiconv.2.dylib $out/bin/kanata
    done
    codesign -f -s - $out/bin/kanata
    ${assertNoStoreLinks "$out/bin/kanata"}
  '';

  # Fails the build if a binary bound for /usr/local/bin still loads anything
  # from /nix/store (see kanataPortable).
  assertNoStoreLinks = bin: ''
    if otool -L ${bin} | tail -n +2 | grep -q /nix/store; then
      echo "${bin} still links /nix/store:" >&2
      otool -L ${bin} >&2
      exit 1
    fi
  '';

  # kanata 1.11 has no hotplug (CLAUDE.md, kanata section), and unplugging a
  # seized keyboard mid-session wedged input badly enough to need a hard
  # power-off. This watches IOKit for keyboards coming and
  # going and runs kanataHotplugAction once the change settles.
  kanataHotplug = pkgs.runCommandCC "kanata-hotplug"
    {
      nativeBuildInputs = [ pkgs.darwin.cctools ];
    } ''
    mkdir -p $out/bin
    $CC -O2 -Wall -Werror -o $out/bin/kanata-hotplug ${./hotplug.c} \
      -framework IOKit -framework CoreFoundation
    ${assertNoStoreLinks "$out/bin/kanata-hotplug"}
  '';

  # Restart, never start: a kanata stopped on purpose (emergency exit, or
  # `kanata-ctl stop`) must stay stopped when a keyboard is plugged in. Plain
  # /bin/sh with no nix references, like the other /usr/local/bin helpers.
  kanataHotplugAction = pkgs.writeTextFile {
    name = "kanata-hotplug-restart";
    executable = true;
    text = ''
      #!/bin/sh
      # Restart the kanata LaunchDaemon if (and only if) it is running.
      /bin/launchctl print system/${kanataLabel} 2>/dev/null \
        | /usr/bin/grep -q 'state = running' || exit 0
      exec /bin/launchctl kickstart -k system/${kanataLabel}
    '';
  };

  cfgPath = "${config.home.homeDirectory}/.config/kanata/kanata.kbd";

  # Validate the config at build time so a typo fails `home-manager switch`
  # instead of leaving a root LaunchDaemon crash-looping with a dead keyboard.
  kanataConfig = pkgs.runCommand "kanata.kbd" { } ''
    cp ${./kanata.kbd} $out
    ${kanata}/bin/kanata --cfg $out --check
  '';

  # kanata runs as root from a LaunchDaemon, which has no Aqua session — `open`
  # called directly from it either fails or launches the app as root. Re-enter
  # the console user's GUI session instead. Plain /bin/sh with no nix references
  # so it stays valid once copied to /usr/local/bin.
  kanataOpen = pkgs.writeTextFile {
    name = "kanata-open";
    executable = true;
    text = ''
      #!/bin/sh
      # Activate a macOS app in the logged-in user's GUI session, from root.
      #
      #   kanata-open -b <bundle-id>   let LaunchServices pick the app
      #   kanata-open -hm <AppName>    activate the running Home Manager app,
      #                                else launch the current build by path
      #
      # -hm resolves the app by path, because LaunchServices keys on bundle id
      # and keeps resolving an older /nix/store build after an update. A running
      # instance is only focused when it *is* the current build; if the store
      # path under ~/Applications/Home Manager Apps differs from the running
      # executable, the shortcut opens the current build as a second instance
      # instead (`open -n`). Focusing the stale one would have kept it alive
      # forever and made the build on screen unverifiable: WezTerm stayed on the
      # pre-dictation-fix build for a day that way.
      # The stale window is left alone so it is visible as stale; quit it by hand.
      set -eu
      uid=$(/usr/bin/stat -f %u /dev/console 2>/dev/null || echo 0)
      [ "$uid" -eq 0 ] && exit 0

      if [ "''${1:-}" = "-hm" ]; then
        name=''${2:?kanata-open -hm needs an app name}
        user=$(/usr/bin/stat -f %Su /dev/console)
        home=$(/usr/bin/dscl . -read "/Users/$user" NFSHomeDirectory 2>/dev/null | /usr/bin/awk '{print $2}')
        [ -n "$home" ] || home="/Users/$user"
        app="$home/Applications/Home Manager Apps/$name.app"
        [ -d "$app" ] || { echo "kanata-open: no such app: $app" >&2; exit 1; }
        plist="$app/Contents/Info.plist"
        exe=$(/usr/bin/plutil -extract CFBundleExecutable raw "$plist" 2>/dev/null || true)
        shift 2
        # The build this shortcut should reach: follow the HM symlink into the store.
        cur=$(cd "$app" 2>/dev/null && /bin/pwd -P) || cur="$app"
        # Which build it is, not which file: the app bundle and the running
        # executable do not always share a prefix. Alacritty's bundle wrapper
        # execs <build>/bin/alacritty, outside <build>/Applications/Alacritty.app,
        # so key on the store root the bundle resolves to.
        build=$(printf '%s\n' "$cur" | /usr/bin/sed -n 's|^/nix/store/\([^/]*\)/.*|\1|p')
        fresh=0
        stale=0
        if [ -n "$exe" ]; then
          for pid in $(/usr/bin/pgrep -x "$exe" 2>/dev/null || true); do
            path=$(/bin/ps -o comm= -p "$pid" 2>/dev/null || true)
            [ -n "$path" ] || continue
            case "$path" in
              "/nix/store/$build/"* | "$cur"/*) fresh=1 ;;
              *) stale=1 ;;
            esac
          done
        fi
        # Focus by path, never by bundle id: with two builds registered,
        # `open -b` resolves through LaunchServices and can LAUNCH the older
        # build instead of focusing the running one (seen 8 Dec: an old-build
        # wezterm-gui appeared right after a `-b`).
        if [ "$stale" = 1 ]; then
          echo "kanata-open: $name: running instance is a different build;" \
            "opening $cur as a second instance" >&2
          set -- -n "$cur" "$@"
        else
          set -- "$cur" "$@"
        fi
      fi

      exec /bin/launchctl asuser "$uid" /usr/bin/sudo -u "#$uid" /usr/bin/open "$@"
    '';
  };

  # Same session-hopping trick as kanata-open, for the one binding that is not
  # an app launch. Toggling via System Events (rather than `defaults write
  # AppleInterfaceStyle`) is what makes running apps repaint immediately; the
  # cost is that osascript needs an Automation grant for System Events, which
  # macOS asks for the first time this fires.
  kanataDarkMode = pkgs.writeTextFile {
    name = "kanata-dark-mode";
    executable = true;
    text = ''
      #!/bin/sh
      # Toggle macOS light/dark appearance, from root.
      set -eu
      uid=$(/usr/bin/stat -f %u /dev/console 2>/dev/null || echo 0)
      [ "$uid" -eq 0 ] && exit 0
      exec /bin/launchctl asuser "$uid" /usr/bin/sudo -u "#$uid" /usr/bin/osascript \
        -e 'tell application "System Events" to tell appearance preferences to set dark mode to not dark mode'
    '';
  };

  # `lrld` reports only to /var/log/kanata.log, which is useless at the moment
  # you press the chord — you cannot tell a reload from a dead binding. This
  # turns the log line into a sound + notification. kanata runs `cmd` actions on
  # their own thread (src/kanata/cmd.rs), so sleeping here does not stall the
  # keyboard; the reload is logged asynchronously, hence watching the tail of
  # the log rather than assuming success.
  kanataReloadPing = pkgs.writeTextFile {
    name = "kanata-reload-ping";
    executable = true;
    text = ''
      #!/bin/sh
      # Report the outcome of a kanata live reload, from root.
      set -eu
      LOG=/var/log/kanata.log
      uid=$(/usr/bin/stat -f %u /dev/console 2>/dev/null || echo 0)
      [ "$uid" -eq 0 ] && exit 0

      from=$(/usr/bin/stat -f %z "$LOG" 2>/dev/null || echo 0)
      /bin/sleep 1
      new=$(/usr/bin/tail -c "+$((from + 1))" "$LOG" 2>/dev/null || true)

      case "$new" in
        *"live reload failed"*)
          sound=Basso; msg="config rejected — old one still live" ;;
        *"Live reload successful"*)
          sound=Glass; msg="config reloaded" ;;
        *)
          sound=Funk;  msg="no reload logged" ;;
      esac

      asuser() { /bin/launchctl asuser "$uid" /usr/bin/sudo -u "#$uid" "$@"; }

      asuser /usr/bin/afplay "/System/Library/Sounds/$sound.aiff" || true
      # Best-effort: notifications from osascript need a Notifications grant,
      # and are silently dropped without one. The sound is the reliable signal.
      asuser /usr/bin/osascript \
        -e "display notification \"$msg\" with title \"kanata\"" || true
    '';
  };

  # kanata 1.12 pins Karabiner-DriverKit-VirtualHIDDevice 6.2.0 — pqrs ships
  # protocol changes between minor versions, so 6.6.0 (nixpkgs' `karabiner-dk`)
  # is not a safe substitute. Pinned + hash-checked here; installed with
  # `kanata-ctl driver-install`, since a DriverKit system extension has to live
  # outside the nix store and be approved by the user.
  karabinerDriverPkg = pkgs.fetchurl {
    url = "https://github.com/pqrs-org/Karabiner-DriverKit-VirtualHIDDevice/releases/download/v6.2.0/Karabiner-DriverKit-VirtualHIDDevice-6.2.0.pkg";
    hash = "sha256-noxGI58HSBYSQeQkRIV5ASJOXIL1tYoXMd9McL8HNqg=";
  };

  vhidDaemon = "/Library/Application Support/org.pqrs/Karabiner-DriverKit-VirtualHIDDevice/Applications/Karabiner-VirtualHIDDevice-Daemon.app/Contents/MacOS/Karabiner-VirtualHIDDevice-Daemon";
  vhidManager = "/Applications/.Karabiner-VirtualHIDDevice-Manager.app/Contents/MacOS/Karabiner-VirtualHIDDevice-Manager";

  kanataLabel = "dev.kanata.kanata";
  vhidLabel = "org.pqrs.Karabiner-VirtualHIDDevice-Daemon";
  hotplugLabel = "dev.kanata.hotplug";

  mkPlist = name: attrs: pkgs.writeText name (lib.generators.toPlist { } attrs);

  # The standalone DriverKit package installs no launchd job of its own (only
  # Karabiner-Elements supervises this daemon), so kanata needs us to run it.
  vhidPlist = mkPlist "${vhidLabel}.plist" {
    Label = vhidLabel;
    ProgramArguments = [ vhidDaemon ];
    RunAtLoad = true;
    KeepAlive = true;
    StandardOutPath = "/var/log/karabiner-vhid-daemon.log";
    StandardErrorPath = "/var/log/karabiner-vhid-daemon.log";
  };

  # Points at /usr/local/bin/kanata rather than the store path on purpose:
  # macOS keys Input Monitoring / Accessibility grants on the executable's path
  # (plus its signature — see install-bin), so the path at least stays stable.
  kanataPlist = mkPlist "${kanataLabel}.plist" {
    Label = kanataLabel;
    ProgramArguments = [ "/usr/local/bin/kanata" "--cfg" cfgPath "--no-wait" ];
    RunAtLoad = true;
    # Restart on crash, but let the LCtrl+Space+Escape emergency exit (which
    # exits 0) actually stop kanata rather than being undone by launchd.
    KeepAlive = { SuccessfulExit = false; };
    ProcessType = "Interactive";
    StandardOutPath = "/var/log/kanata.log";
    StandardErrorPath = "/var/log/kanata.log";
  };

  # Root so the action can kickstart a system-domain job. Like kanata, it runs
  # from /usr/local/bin: launchd starts it before /nix is mounted at boot.
  hotplugPlist = mkPlist "${hotplugLabel}.plist" {
    Label = hotplugLabel;
    ProgramArguments = [ "/usr/local/bin/kanata-hotplug" "/usr/local/bin/kanata-hotplug-restart" ];
    RunAtLoad = true;
    KeepAlive = true;
    StandardOutPath = "/var/log/kanata-hotplug.log";
    StandardErrorPath = "/var/log/kanata-hotplug.log";
  };

  kanata-ctl = pkgs.writeShellScriptBin "kanata-ctl" ''
    set -euo pipefail

    KANATA_BIN=${kanataPortable}/bin/kanata
    CFG=${lib.escapeShellArg cfgPath}
    DEST_BIN=/usr/local/bin/kanata
    DEST_OPEN=/usr/local/bin/kanata-open
    DEST_DARK=/usr/local/bin/kanata-dark-mode
    DEST_PING=/usr/local/bin/kanata-reload-ping
    DEST_HOTPLUG=/usr/local/bin/kanata-hotplug
    DEST_HOTPLUG_ACTION=/usr/local/bin/kanata-hotplug-restart
    KANATA_PLIST=/Library/LaunchDaemons/${kanataLabel}.plist
    VHID_PLIST=/Library/LaunchDaemons/${vhidLabel}.plist
    HOTPLUG_PLIST=/Library/LaunchDaemons/${hotplugLabel}.plist

    # kickstart only works on an already-loaded service, and bootstrap only on
    # an unloaded one — so dispatch on the current state rather than making the
    # caller care whether the daemon happens to be booted out. The `print` probe
    # is readable unprivileged; only the mutating calls need sudo.
    reload_daemon() {
      if launchctl print "system/$1" >/dev/null 2>&1; then
        sudo launchctl kickstart -k "system/$1"
      else
        sudo launchctl bootstrap system "$2"
      fi
    }

    usage() {
      cat <<'EOF'
    kanata-ctl — manage the kanata keyboard remapper on macOS

      check            validate ~/.config/kanata/kanata.kbd
      driver-install   install + activate Karabiner-DriverKit-VirtualHIDDevice 6.2.0
      driver-status    show whether the DriverKit extension is activated
      install-bin      copy kanata + its helper scripts to /usr/local/bin (no daemons)
      permissions      ask macOS for Input Monitoring / Accessibility grants
      foreground       run kanata in this terminal (ctrl-c to stop) — do this first
      install          install /usr/local/bin/kanata + the LaunchDaemons and start
      restart          restart the kanata LaunchDaemon
      stop / start     stop or start the kanata LaunchDaemon
      status           show the LaunchDaemons
      logs             tail /var/log/kanata.log (and the hotplug watcher's log)
      uninstall        remove the LaunchDaemons and /usr/local/bin copies

    Emergency exit while kanata is running: LCtrl + Space + Escape.
    EOF
    }

    case "''${1:-}" in
      check)
        "$KANATA_BIN" --cfg "$CFG" --check
        ;;

      driver-install)
        echo "==> installing Karabiner-DriverKit-VirtualHIDDevice 6.2.0"
        sudo /usr/sbin/installer -pkg ${karabinerDriverPkg} -target /
        echo "==> activating the driver extension"
        sudo ${lib.escapeShellArg vhidManager} forceActivate
        cat <<'EOF'

    If macOS asked for approval, allow it under
      System Settings > General > Login Items & Extensions > Driver Extensions
    then re-run:  kanata-ctl driver-status
    EOF
        ;;

      driver-status)
        systemextensionsctl list | grep -i -E "pqrs|Karabiner" \
          || echo "no Karabiner driver extension registered yet"
        ;;

      permissions)
        # Deliberately not under sudo: the TCC prompt has to land in the
        # console user's session. The flag only exists from kanata 1.12; on
        # 1.11 the prompts appear the first time kanata grabs the keyboard,
        # i.e. on `kanata-ctl foreground`.
        if "$DEST_BIN" --help 2>&1 | grep -q -- --macos-request-permissions; then
          "$DEST_BIN" --macos-request-permissions || true
        else
          echo "This kanata build has no --macos-request-permissions;"
          echo "run 'kanata-ctl foreground' once and answer the prompts."
        fi
        echo
        echo "Grant BOTH, for /usr/local/bin/kanata, in System Settings > Privacy & Security:"
        echo "  - Input Monitoring"
        echo "  - Accessibility (called 'Device Control and Data Access' on macOS 27+)"
        echo "    (open \"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility\")"
        ;;

      install-bin)
        "$KANATA_BIN" --cfg "$CFG" --check
        # The binary is ad-hoc signed, so TCC records its cdhash next to the
        # path: a changed binary is refused ("Failed to match existing code
        # requirement") even though the grant still shows as on, and toggling
        # it does not refresh the stored hash.
        kanata_changed=
        cmp -s "$KANATA_BIN" "$DEST_BIN" || kanata_changed=1
        sudo /usr/bin/install -d -m 0755 /usr/local/bin
        sudo /usr/bin/install -m 0755 "$KANATA_BIN" "$DEST_BIN"
        sudo /usr/bin/install -m 0755 ${kanataOpen} "$DEST_OPEN"
        sudo /usr/bin/install -m 0755 ${kanataDarkMode} "$DEST_DARK"
        sudo /usr/bin/install -m 0755 ${kanataReloadPing} "$DEST_PING"
        sudo /usr/bin/install -m 0755 ${kanataHotplug}/bin/kanata-hotplug "$DEST_HOTPLUG"
        sudo /usr/bin/install -m 0755 ${kanataHotplugAction} "$DEST_HOTPLUG_ACTION"
        echo "==> installed $DEST_BIN, $DEST_OPEN, $DEST_DARK, $DEST_PING, $DEST_HOTPLUG, $DEST_HOTPLUG_ACTION"
        if [ -n "$kanata_changed" ]; then
          echo
          echo "!! $DEST_BIN changed, so its existing grants no longer apply. In"
          echo "   System Settings > Privacy & Security > Input Monitoring AND"
          echo "   Accessibility ('Device Control and Data Access' on macOS 27+):"
          echo "   REMOVE kanata (-), re-add $DEST_BIN (+), then: kanata-ctl restart"
          echo "   (toggling it off/on is not enough)"
        fi
        ;;

      foreground)
        # Deliberately before `install`: on first run macOS raises the Input
        # Monitoring / Accessibility prompts, and those need a foreground
        # session to land in — from a LaunchDaemon they are silently denied.
        [ -x "$DEST_BIN" ] || "$0" install-bin
        "$KANATA_BIN" --cfg "$CFG" --check
        echo "==> running kanata in the foreground; ctrl-c to stop"
        echo "    (emergency exit if the keyboard misbehaves: LCtrl+Space+Escape)"
        sudo "$DEST_BIN" --cfg "$CFG" --debug
        ;;

      install)
        "$0" install-bin
        sudo /usr/bin/install -m 0644 -o root -g wheel ${vhidPlist} "$VHID_PLIST"
        sudo /usr/bin/install -m 0644 -o root -g wheel ${kanataPlist} "$KANATA_PLIST"
        sudo /usr/bin/install -m 0644 -o root -g wheel ${hotplugPlist} "$HOTPLUG_PLIST"
        for plist in "$VHID_PLIST" "$KANATA_PLIST" "$HOTPLUG_PLIST"; do
          label=$(basename "$plist" .plist)
          sudo launchctl bootout "system/$label" 2>/dev/null || true
          sudo launchctl bootstrap system "$plist"
        done
        echo "==> installed. kanata-ctl status"
        ;;

      restart)
        # Cycle the driver daemon too, and kanata after it. The virtual keyboard
        # is a HID device in its own right, so anything device-scoped about it
        # (notably its System Settings > Modifier Keys entry) is only re-read
        # when it re-attaches.
        reload_daemon ${vhidLabel} "$VHID_PLIST"
        reload_daemon ${kanataLabel} "$KANATA_PLIST"
        ;;

      start)
        reload_daemon ${vhidLabel} "$VHID_PLIST"
        reload_daemon ${kanataLabel} "$KANATA_PLIST"
        ;;

      stop)
        sudo launchctl bootout "system/${kanataLabel}" || true
        ;;

      status)
        for label in ${vhidLabel} ${kanataLabel} ${hotplugLabel}; do
          echo "== $label"
          launchctl print "system/$label" 2>/dev/null \
            | grep -E "^\s+(state|pid|last exit)" || echo "   not loaded"
        done
        ;;

      logs)
        tail -f /var/log/kanata.log /var/log/kanata-hotplug.log
        ;;

      uninstall)
        sudo launchctl bootout "system/${hotplugLabel}" 2>/dev/null || true
        sudo launchctl bootout "system/${kanataLabel}" 2>/dev/null || true
        sudo launchctl bootout "system/${vhidLabel}" 2>/dev/null || true
        sudo rm -f "$KANATA_PLIST" "$VHID_PLIST" "$HOTPLUG_PLIST" \
          "$DEST_BIN" "$DEST_OPEN" "$DEST_DARK" "$DEST_PING" \
          "$DEST_HOTPLUG" "$DEST_HOTPLUG_ACTION"
        echo "==> removed. The DriverKit extension is left installed;"
        echo "    remove it with: sudo '/Library/Application Support/org.pqrs/Karabiner-DriverKit-VirtualHIDDevice/scripts/uninstall/deactivate_driver.sh'"
        ;;

      *)
        usage
        ;;
    esac
  '';
in
{
  home.packages = [ kanata kanata-ctl ];

  home.file.".config/kanata/kanata.kbd".source = kanataConfig;
}
