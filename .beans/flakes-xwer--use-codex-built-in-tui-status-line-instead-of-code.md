---
# flakes-xwer
title: Use Codex built-in TUI status line instead of codex-powerline
status: completed
type: task
priority: normal
created_at: 2026-12-17T15:48:51Z
updated_at: 2026-12-17T15:49:21Z
---

Remove codex-powerline entirely and configure Codex's built-in TUI status line with model-with-reasoning, context-used, context-window-size, used-tokens, git-branch; disable TUI animations.

## Summary of Changes

- `packs/home/container/ai/codex.nix`: managed `~/.codex/config.toml` now sets `tui.status_line = ["model-with-reasoning" "context-used" "context-window-size" "used-tokens" "git-branch"]` and `tui.animations = false` (built-in Codex TUI status line, matching the work flakes setup).
- Deleted `packs/home/container/ai/codex-powerline.nix` and `codex-powerline.settings.json`, removing the `codex-powerline` package, `codex-powerline-deepseek` launcher, and settings-seeding activation.
- `packs/home/container/abbrs.nix`: `x` back to `codex --dangerously-bypass-approvals-and-sandbox`, `xk` back to `codex-deepseek`.
- Built/activated `yj@yolo`; live config has the native status_line/animations settings, Codex parses it for default and deepseek profiles, and `codex-powerline` binaries/settings are gone.
