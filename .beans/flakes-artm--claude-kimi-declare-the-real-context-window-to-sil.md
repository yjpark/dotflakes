---
# flakes-artm
title: 'claude-kimi: declare the real context window to silence the unknown-model warning'
status: completed
type: bug
priority: normal
created_at: 2026-12-02T17:18:20Z
updated_at: 2026-12-02T17:26:26Z
---

Same startup warning as claude-deepseek: Claude Code does not recognize `k3.1-pro` / `kimi-for-coding`, so it assumes a 1M window. Unlike DeepSeek, Kimi models may not have a 1M window, so declaring the real value with `CLAUDE_CODE_MAX_CONTEXT_TOKENS` (and an auto-compact window) matters: otherwise sessions can grow past what the API accepts.

Mirror the claude-deepseek fix in `packs/home/container/scripts/claude-kimi.bash` once the real context windows for `k3.1-pro` and `kimi-for-coding` are confirmed from Kimi docs.

## Todo

- [x] Create this bean
- [x] Confirm the context window for `k3.1-pro` and `kimi-for-coding`: both 1048576 on Pro+/Allegretto+ (user confirmed tier)
- [x] Edit `claude-kimi.bash` with the right declaration (`[1m]` on opus/fable/sonnet, plain haiku, both context vars 1048576)
- [x] Verify: `bash -n` passes; startup emits no warning; live call blocked by Kimi monthly quota (HTTP 429), so no successful end-to-end turn
- [x] Activate home and verify the installed launcher
- [x] Commit

## Summary of Changes

- `claude-kimi.bash` now passes `k3.1-pro[1m]` (opus/fable) and `kimi-for-coding[1m]` (sonnet), keeps haiku plain, and sets `CLAUDE_CODE_MAX_CONTEXT_TOKENS=1048576` plus `CLAUDE_CODE_AUTO_COMPACT_WINDOW=1048576` — the official Kimi Code 1M configuration for Pro+/Allegretto+ plans.
- Runtime windows from Kimi's shipped model catalog: `k3.1-pro` and `kimi-for-coding` are both 1048576; `k3-256k` and `kimi-for-coding-highspeed` are 262144.
- Verified `bash -n`, the installed launcher after `mise run _activate-home`, and that startup no longer prints the "isn't recognized" line. A live `--print` turn could not complete: the Kimi endpoint returns HTTP 429 `exceeded_current_quota_error` (monthly usage limit reached, resets next cycle). The request itself is accepted with the `[1m]` names.

Follow-up: re-run a live `claude-kimi -p` once the quota resets, and consider whether the monthly quota deserves its own bean.
