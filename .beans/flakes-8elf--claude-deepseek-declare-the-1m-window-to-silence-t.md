---
# flakes-8elf
title: 'claude-deepseek: declare the 1M window to silence the unknown-model warning'
status: completed
type: bug
priority: normal
created_at: 2026-12-02T17:15:27Z
updated_at: 2026-12-02T17:16:48Z
---

Claude Code (2.1.332) warns at startup: `Model "deepseek-flash" isn't recognized · context assumed to be 1m tokens`.

DeepSeek's official Claude Code integration (api-docs.deepseek.com/quick_start/agent_integrations/claude_code/) recommends `deepseek-flash[1m]` for the model names plus `CLAUDE_CODE_AUTO_COMPACT_WINDOW=786432`. In Claude Code 2.1.332 the unknown-model notice is emitted only from the `unknown-model` auto-compact source; setting `CLAUDE_CODE_AUTO_COMPACT_WINDOW` resolves the source to `env` and suppresses it, and the `[1m]` suffix declares the long context (DeepSeek pricing: both models are 1M context / 384K max output).

## Todo

- [x] Create this bean
- [x] Edit `packs/home/container/scripts/claude-deepseek.bash`: add `[1m]` to the opus/fable/sonnet model names, keep haiku plain, and export `CLAUDE_CODE_AUTO_COMPACT_WINDOW=786432`
- [x] Verify `bash -n` and a live `claude-deepseek --print` run shows no warning (both sonnet and opus mappings returned "ok", zero warning lines)
- [x] Activate home and verify the installed launcher
- [x] Commit

## Summary of Changes

- `claude-deepseek.bash` now passes `deepseek-v4-pro[1m]` (opus/fable) and `deepseek-flash[1m]` (sonnet), keeps haiku plain, and exports `CLAUDE_CODE_AUTO_COMPACT_WINDOW=786432`, matching DeepSeek's official Claude Code setup.
- Why it works: in Claude Code 2.1.332 the notice is only emitted when the auto-compact source resolves to `unknown-model`; an explicit `CLAUDE_CODE_AUTO_COMPACT_WINDOW` resolves it to `env` first. `[1m]` declares the real 1M window (DeepSeek: 1M context, 384K max output) instead of relying on the assumed default.
- Verified `bash -n`, then live `--print` calls through the launcher for both the sonnet and opus mappings: both returned `ok`, and stderr had no "isn't recognized / context assumed" lines. Claude Code strips the `[1m]` suffix before the API call.
- Activated via `mise run _activate-home`; the installed launcher carries both changes.

Note: stderr still logs a `[claude-code:unrecognized_model]` telemetry event for the custom names; it is not user-visible.
