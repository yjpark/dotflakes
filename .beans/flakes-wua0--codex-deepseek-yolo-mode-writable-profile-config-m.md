---
# flakes-wua0
title: codex-deepseek yolo mode, writable profile config, more edger repos
status: completed
type: task
priority: normal
created_at: 2026-12-17T11:35:28Z
updated_at: 2026-12-17T11:37:07Z
---

Make codex-deepseek default to yolo mode (approval_policy=never, sandbox_mode=danger-full-access); make ~/.codex/deepseek.config.toml a writable merged file so Codex hook-trust/config writes stop failing on the Nix symlink; add all ~/agents/edger git repos (hub, jig, kinora, kudo, kura, moco, tsui) to Codex trusted projects and yolo puppet cwds.

## Summary of Changes

- `packs/home/container/ai/codex.nix`: deepseek profile config now sets `approval_policy = "never"` and `sandbox_mode = "danger-full-access"` (yolo mode), and is generated as a writable merged file (`~/.codex/deepseek.config.toml`, mode 600) by the same activation merge as `config.toml` instead of a read-only Nix symlink. The merge replaces stale symlinks and preserves Codex-written keys (e.g. `hooks.state.*.trusted_hash`), fixing the failed config/hook-trust writes under `codex-deepseek`.
- Codex trusted projects now cover all `~/agents/edger` git repos: hub, jig, kinora, kudo, kura, moco, tsui (plus flakes, hands, irori).
- yolo puppet recipe `cwds` updated with the same repos.
- Built and activated `yj@yolo`; verified live configs, merge behavior with a synthetic `hooks.state` entry, and `codex-deepseek mcp list` loads the profile.
