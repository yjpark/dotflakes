---
# flakes-47sk
title: Add container Claude Kimi launcher
status: completed
type: feature
priority: normal
created_at: 2026-11-30T15:01:57Z
updated_at: 2026-11-30T15:11:16Z
---

Add claude-kimi in the container profile, mirroring claude-deepseek: Kimi Code subscription models via the Anthropic-compatible endpoint, k3.1-pro as Opus and kimi-for-coding (K2.8 Preview) as Sonnet, using the existing kimi CLI OAuth login.

## Design

- Endpoint: `https://api.kimi.com/coding/` (Anthropic Messages compatible; do not append `/v1`).
- Auth: reuse the kimi CLI OAuth login in `~/.kimi-code/credentials/kimi-code.json`. `claude-kimi` passes an inline `--settings` apiKeyHelper, `kimi-auth-token`, which prints a fresh access token and refreshes it through `https://auth.kimi.com/api/oauth/token` (client id from kimi-code) while coordinating on the same `oauth/kimi-code.lock` directory kimi-code uses.
- Access tokens live 15 minutes; Claude Code caches apiKeyHelper output, so the wrapper sets `CLAUDE_CODE_API_KEY_HELPER_TTL_MS=240000` to re-fetch before expiry.
- Models: Opus/Fable = `k3.1-pro` (K3.1 Pro), Sonnet/Haiku = `kimi-for-coding` (K2.8 Preview), default `opusplan` like claude-deepseek.
- Add `ck`/`cks`/`cko`/`ckh`/`ckn` fish abbreviations; leave the existing `c*` (deepseek) and `k` (kimi CLI) abbreviations unchanged.

## Todos

- [x] Add `packs/home/container/scripts/claude-kimi.bash`
- [x] Add `packs/home/container/scripts/kimi-auth-token.bash`
- [x] Add `ck*` abbreviations to `packs/home/container/abbrs.nix`
- [x] Build `yj@yolo` Home Manager config and verify wrapper args/models
- [x] Verify token refresh and mock Anthropic round trip without exposing credentials
- [x] Commit code and bean

## Summary of Changes

- Added `packs/home/container/scripts/claude-kimi.bash`: points Claude Code at `https://api.kimi.com/coding/`, defaults to `opusplan`, maps Opus/Fable to `k3.1-pro` and Sonnet/Haiku to `kimi-for-coding` (K2.8 Preview), clears conflicting Anthropic env vars, and scopes an inline `apiKeyHelper` setting to this launcher.
- Added `packs/home/container/scripts/kimi-auth-token.bash`: prints a valid access token from the existing kimi CLI login, refreshing through `auth.kimi.com` while holding the same `oauth/kimi-code.lock` directory kimi-code uses, then writes the rotated token pair back atomically with mode 600.
- Added `ck`, `cks`, `cko`, `ckh`, `ckn` abbreviations; `c*` (deepseek) and `k` (kimi CLI) are unchanged.

## Verification

- `bash -n` on both scripts; `nix fmt --check` clean.
- Offline `yj@yolo` Home Manager build succeeded; built profile contains `claude-kimi` and `kimi-auth-token`, and fish config has the new abbreviations.
- Stub-`claude` run confirmed base URL, tier mappings, TTL, arg forwarding, and that leaked `ANTHROPIC_API_KEY`/`ANTHROPIC_AUTH_TOKEN`/model vars are cleared.
- Helper returned the stored token; against a mock OAuth endpoint it refreshed, wrote the rotated pair (mode 600), waited for and released the shared lock.
- Mock Anthropic round trip with the built helper returned `ok`, proving the apiKeyHelper path.
- Live Kimi endpoint accepted the OAuth token (Bearer and x-api-key) but replied HTTP 429: the subscription monthly usage quota is exhausted. No live completion could be verified until the quota resets or extra usage is purchased.

## Activation

Activated the built `yj@yolo` Home Manager generation in the yolo container. The profile exposes `claude-kimi` and `kimi-auth-token`; `claude-kimi --version` runs, the helper returns a token, and `~/.config/fish/config.fish` contains the `ck*` abbreviations. Live model calls remain blocked by the subscription quota (HTTP 429).

## Follow-up

Abbreviations were simplified in flakes-1zea: `ck` is now claude-deepseek, `cm` is claude-kimi, and `c` is plain claude. The model-specific abbreviations from this bean were removed.
