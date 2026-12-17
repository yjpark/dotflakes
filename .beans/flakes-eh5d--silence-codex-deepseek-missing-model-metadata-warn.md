---
# flakes-eh5d
title: Silence codex-deepseek missing model metadata warning
status: completed
type: bug
priority: normal
created_at: 2026-12-17T14:37:37Z
updated_at: 2026-12-17T14:40:41Z
---

codex-deepseek prints: Model metadata for `deepseek-flash` not found. Defaulting to fallback metadata; this can degrade performance and cause issues.

## Summary of Changes

- `packs/home/container/ai/codex.nix`: added a generated Codex model catalog (`codex-deepseek-model-catalog.json`) built from `codex debug models --bundled` plus `deepseek-flash` and `deepseek-v4-pro` entries templated from a bundled model, and wired it into the deepseek profile as `model_catalog_json` (also inherited by `codex-deepseek-app-server` via `-c` overrides).
- Built and activated `yj@yolo`; verified `~/.codex/deepseek.config.toml` points at the catalog and a live `codex-deepseek exec` smoke test returns OK without the missing model metadata warning.
