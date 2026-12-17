---
# flakes-zhbj
title: Codex powerline status bar
status: completed
type: feature
priority: normal
created_at: 2026-12-17T12:21:34Z
updated_at: 2026-12-17T12:32:09Z
---

Package @powerline-dev/codex-powerline-cli (codex-powerline) declaratively, seed a ccline-like nord powerline layout config, add a codex-powerline-deepseek launcher, and wire fish abbrs x/xk to it.

## Summary of Changes

- Packaged `@powerline-dev/codex-powerline-cli` 1.0.7 declaratively in `packs/home/container/ai/codex-powerline.nix` (bundled dist + node-pty built with node-gyp + ws + @xterm/headless).
- Seeded a writable ccline-style single-row nord powerline layout (model, context, cwd, git branch, 5h/weekly usage, permissions) at `~/.config/codex-powerline/settings.json` on activation if absent.
- Added `codex-powerline-deepseek` launcher (sets `CODEX_POWERLINE_CODEX` to `codex-deepseek`).
- Added `codex-deepseek-app-server` and made `codex-deepseek` route `app-server` invocations through it with the deepseek profile settings as `-c` overrides (app-server rejects `--profile`, needed by codex-powerline's bridge).
- Wired fish abbrs: `x` = `codex-powerline run --yolo-on-open`, `xk` = `codex-powerline-deepseek`.
- Activated yolo and verified `codex-powerline-deepseek` renders the footer (deepseek-flash, cwd, branch, Full Access) and hook trust persists in `~/.codex/config.toml`.
