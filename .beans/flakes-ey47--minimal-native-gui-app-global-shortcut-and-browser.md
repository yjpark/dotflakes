---
# flakes-ey47
title: Minimal native GUI app, global shortcut, and browser/bookmark setup (macOS + Windows)
status: todo
type: feature
priority: normal
created_at: 2026-12-12T14:03:58Z
updated_at: 2026-12-12T14:07:17Z
---

Capture YJ's minimal new-machine GUI setup direction (2026-12-12): stay with native apps on Windows rather than WSL, since shells run on Linux hosts over SSH and kudo will become a cross-platform app. Heavy editor use is minimal thanks to agentic tools.

## Pain points to solve declaratively
1. GUI apps (browsers + terminals only):
   - macOS: manage via nixpkgs / nix-darwin homebrew.casks (see flakes-w1lx).
   - Windows: manage via WinGet Configuration (winget configure) or PowerShell DSC for Chrome, Windows Terminal, PowerToys.
2. Global shortcuts to switch apps:
   - macOS: Raycast/Alfred or skhd/Karabiner-Elements + declarative config; or system.defaults com.apple.symbolichotkeys.
   - Windows: PowerToys (Run / Keyboard Manager / FancyZones) JSON settings under %LOCALAPPDATA%\Microsoft\PowerToys, or AutoHotkey script.
3. Browser settings & bookmarks:
   - Near-term: evaluate Chrome managed policies / preferences.json (or nix-darwin system.defaults) for a minimal, reproducible browser setup.
   - Longer-term: manage bookmarks in YJ's own ~/.irori and open them via a quick launcher instead of relying on browser sync.

Relates to [[flakes-w1lx]] (nix-darwin service coverage), [[flakes-tnjz]] (x1 WSL - may be superseded by native-only approach), and [[flakes-5s7l]] (diag-ssh for Windows OpenSSH).

## Keyboard remapper option: Kanata (2026-12-12)
YJ uses Kanata on their work Mac and likes it. Kanata (Rust, cross-platform: macOS/Windows/Linux) can unify global shortcuts/remaps/layers across machines with one .kbd config:
- macOS: pkgs.kanata in nixpkgs + Karabiner DriverKit VirtualHIDDevice driver (Homebrew cask) + root launchd.daemons entry via nix-darwin (flakes-w1lx).
- Windows: native kanata via WinGet (jtroo.kanata) + Interception driver, same .kbd config.
- Linux/NixOS: services.kanata / pkgs.kanata (could replace xremap if desired).
