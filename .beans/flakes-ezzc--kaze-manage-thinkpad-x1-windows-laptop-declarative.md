---
# flakes-ezzc
title: 'kaze: manage ThinkPad X1 Windows laptop declaratively'
status: in-progress
type: feature
created_at: 2026-12-31T15:48:31Z
updated_at: 2026-12-31T15:48:31Z
---

Minimal, native-only declarative Windows management in `.flakes` for YJ's ThinkPad X1 laptop — no VMs or WSL, only native Windows apps.

## Codename

**`kaze`** (風, "wind") — ThinkPad X1 laptop, matching the `sora` (空, "sky") Japanese romaji codename theme (3–7 lowercase ASCII letters, no macrons/hyphens).

## Decisions

- **Declarative app layer:** `winget configure` with Microsoft DSC v3 (`Microsoft.WinGet/Package`, `dscv3` processor) — built into Windows 11, idempotently adopts already-installed apps.
- **Core GUI apps & essentials:**
  - `Google.Chrome` (Chrome)
  - `ClashVergeRev.ClashVergeRev` (ClashMeta / Mihomo GUI, Rust + Tauri 2)
  - `Google.Antigravity` (Antigravity)
  - `Google.GeminiDesktop` (Gemini desktop app)
  - `Obsidian.Obsidian` (Obsidian)
  - `Bitwarden.Bitwarden` (Bitwarden)
  - `ZedIndustries.Zed` (Zed)
  - `wez.wezterm` (WezTerm — backup to built-in Windows Terminal; Kitty has no official native Windows port)
  - `Git.Git` (Git for Windows — also supplies Git Bash for `diag-grant` compatibility)
  - `AutoHotkey.AutoHotkey` (AutoHotkey v2)
  - `Tailscale.Tailscale` (for Headscale mesh + `diag-grant`)
- **Keyboard shortcuts:** AutoHotkey v2 (`windows/keys.ahk`), scoped strictly to:
  - Global app quick-switcher (`Ctrl+Alt+<key>`, aligned with macOS `kanata.kbd` where applicable)
  - `Ctrl+Tab` → `Win+Tab` (Task View)
  - `Shift+Ctrl+Alt+r` → live reload script
- **Remote diagnostics (`diag-grant`):** Compatible with existing `mixins/nixos/services/diag-grants/diag-ssh.bash` once Windows OpenSSH uses Git Bash as `DefaultShell` and `Match Group administrators` is commented out in `C:\ProgramData\ssh\sshd_config`.

## State

```
state:       ready to apply on kaze (ThinkPad X1)
where:       windows/bootstrap.ps1, windows/common.dsc.yaml, windows/hosts/kaze.dsc.yaml, windows/keys.ahk, windows/README.md
next_action: Run bootstrap.ps1 or follow windows/README.md on ThinkPad X1 (rename to kaze, cleanup WSL, winget configure, link keys.ahk, enable OpenSSH + diag-grant)
```

## Checklist

- [x] Choose codename (`kaze`, 風)
- [x] Add `windows/bootstrap.ps1` (1-liner fresh-Windows SSH + Git Bash bootstrap for `diag-grant`)
- [x] Add `windows/common.dsc.yaml` (DSC v3 core packages)
- [x] Add `windows/hosts/kaze.dsc.yaml` (ThinkPad X1 host config)
- [x] Add `windows/keys.ahk` (AutoHotkey v2 quick-switcher + Task View)
- [x] Add `windows/README.md` (takeover, WSL/legacy cleanup, OpenSSH + `diag-grant` guide)
- [ ] Apply and verify on `kaze` (ThinkPad X1)
