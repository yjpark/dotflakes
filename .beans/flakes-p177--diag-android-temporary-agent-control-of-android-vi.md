---
# flakes-p177
title: 'diag-android: temporary agent control of Android via wireless ADB'
status: todo
type: feature
priority: normal
created_at: 2026-12-10T15:45:16Z
updated_at: 2026-12-10T15:45:16Z
---

Host-only command (like diag-ssh) that lets an agent container temporarily drive an Android phone over Wireless Debugging (Android 11+), without headscale or permanent ADB keys. Reuses the bridge-local TCP proxy + TTL pattern from flakes-huje.

## Why Android first
Wireless ADB gives both a structured accessibility/UI tree ('uiautomator dump') and screenshots ('screencap'), which headless agents can read directly — far more reliable than pixel-only GUI automation.

## Design (host-only operator UX)
- sudo diag-android <phone-ip>:<adb-port> [duration]   (default 1h; 'allow' optional)
- sudo diag-android pair <phone-ip>:<pair-port>        (interactive 6-digit pairing prompt)
- diag-android list
- sudo diag-android revoke <phone-ip>

## Flow on allow
1. Use a dedicated ephemeral ADB keypair (ADB_VENDOR_KEYS=/run/diag-android/<port>/adbkey) so the container never receives YJ's personal ~/.android/adbkey. If the phone is not yet paired, prompt YJ for the 6-digit Wireless Debugging pairing code and run 'adb pair'.
2. Reuse the transient systemd socket proxy pattern (diag-ssh@<port> or a dedicated diag-android@<port> template) to expose 10.100.0.1:<proxy_port> -> <phone-ip>:<adb_port>. ADB's TLS/CNXN handshake is end-to-end between the container's adb client and adbd on the phone, so a raw TCP proxy works unchanged.
3. Push the ephemeral adbkey + a ready-to-use env/config into yolo. Inside the container the agent runs:
     adb connect 10.100.0.1:<proxy_port>
     adb shell uiautomator dump /sdcard/ui.xml && adb pull /sdcard/ui.xml
     adb exec-out screencap -p > /tmp/screen.png
     adb shell input tap <x> <y>   # or swipe / text / keyevent
   (View screenshots with the multimodal Read tool; verify every mutating action with a fresh dump or screenshot.)
4. Schedule a transient systemd timer for TTL expiry. On revoke/expire: stop the proxy, remove the container's ephemeral adbkey + env, and delete /run/diag-android/<port>/ (wiping the ephemeral private key makes the paired entry on the phone inert).

## Implementation notes
- Host script lives in mixins/nixos/services/diag-grants/diag-android.bash (or its own mixin imported alongside diag-grants), shipped in environment.systemPackages.
- Add pkgs.android-tools to the container pack (packs/home/container/packages/) and optionally a short agent runbook/skill for the screenshot + uiautomator loop.
- Use a distinct proxy port pool (e.g. 22230-22239 on the incus firewalld zone) or share 22220-22229 via pick_port.
- Phone must be unlocked for UI interaction; do not store the device PIN by default. To clear paired devices on the phone, toggle Wireless Debugging off/on.

- [ ] Implement host-only diag-android (ephemeral ADB_VENDOR_KEYS, pair, bridge proxy, TTL)
- [ ] Add android-tools to container pack + screenshot/uiautomator runbook
- [ ] Unit-test arg/port handling; eval-check edger + yolo
- [ ] Live test on an Android 11+ phone (pair, connect, uiautomator dump, screenshot, tap, revoke)

Relates to [[diag-ssh-temporary-root-access-to-unmanaged-hosts]] (flakes-huje) and [[integrate-grant-based-host-diagnosis-and-temporary]] (flakes-wm7z).
