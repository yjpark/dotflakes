---
# flakes-1zea
title: Simplify container Claude abbreviations
status: completed
type: task
priority: normal
created_at: 2026-11-30T15:10:35Z
updated_at: 2026-11-30T15:11:16Z
---

Drop model-specific Claude abbreviations. Use c for plain claude, ck for claude-deepseek, and cm for claude-kimi.

## Summary of Changes

Removed all model-specific Claude abbreviations. Final container set:
- `c` → plain `claude`
- `ck` → `claude-deepseek`
- `cm` → `claude-kimi`
- `k` → `kimi`, `x` → `codex`

Built and activated the `yj@yolo` Home Manager generation; `~/.config/fish/config.fish` now has only these entries (no `cs/co/ch/cn` or `ck*` variants).
