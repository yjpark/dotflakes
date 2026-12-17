---
# flakes-y662
title: Minimal global agent MCP config (external MCPs only in hands)
status: completed
type: task
priority: normal
created_at: 2026-12-17T11:19:56Z
updated_at: 2026-12-17T11:22:57Z
---

Remove external MCP servers (victoriametrics, victorialogs, cloudflare) from global Claude Code, Codex, and Kimi Code configs; drop google-workspace from Kimi Code. Keep only kudo globally. Add agents/hands and agents/irori to Codex trusted projects and yolo puppet cwds.

## Summary of Changes

- Removed external MCP servers (`victoriametrics`, `victorialogs`, `cloudflare`) from global Claude Code (`packs/home/container/programs/claude/settings.nix`), Codex (`packs/home/container/ai/codex.nix`), and Kimi Code (`packs/home/container/ai/kimi-code.nix`); only `kudo` remains wherever kudo-node is enabled.
- Dropped `google-workspace` (and its auth wrapper package) from Kimi Code; external MCPs belong in `~/agents/hands` (which is not wired for Kimi Code yet).
- Added `agents/hands` and `agents/irori` to Codex trusted projects and yolo puppet recipe `cwds`; left out `agents/edger/kinora` (exists) and `agents/finance` (does not exist yet).
- Built and activated `yj@yolo`; verified live configs show only `kudo`. Manually pruned stale external server blocks left in `~/.codex/config.toml` by the merge script (it merges keys but does not delete removed ones).
