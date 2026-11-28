---
# flakes-0gmx
title: Add container Claude DeepSeek launcher
status: completed
type: feature
priority: normal
created_at: 2026-11-28T15:41:51Z
updated_at: 2026-11-28T16:15:31Z
---

## Context

Use the current DeepSeek Anthropic-compatible API from Claude Code in the yolo/container profile, with OneCLI injecting the API credential. Physical-host Claude behavior remains unchanged.

## Approved design

- Add `packs/home/container/scripts/claude-deepseek.bash`; the existing scripts module packages it automatically.
- Set `ANTHROPIC_BASE_URL=https://api.deepseek.com/anthropic` and the placeholder `ANTHROPIC_AUTH_TOKEN=onecli-managed`.
- Default to `opus`, mapping Opus to `deepseek-v4-pro` and Sonnet to `deepseek-flash`.
- Execute `claude "$@"` so permission flags and model overrides pass through unchanged.
- Change only the container `c` abbreviation to `claude-deepseek --dangerously-skip-permissions`.
- Add OneCLI reseed configuration for `DEEPSEEK_API_KEY` on `api.deepseek.com`, injecting `Authorization: Bearer <key>`.
- Keep the real API key in the existing encrypted OneCLI secrets flow; never commit it.

## Sources

- https://api-docs.deepseek.com/quick_start/agent_integrations/claude_code/
- https://api-docs.deepseek.com/quick_start/pricing/

## Acceptance criteria

- [x] Container `c` uses `claude-deepseek`; host `c` and other Claude abbreviations are unchanged.
- [x] The wrapper selects DeepSeek Opus/Sonnet mappings and forwards arguments.
- [x] OneCLI reseed knows how to inject `DEEPSEEK_API_KEY` for `api.deepseek.com`.
- [x] Shell syntax and the `yj@yolo` Home Manager build pass.
- [x] The installed wrapper is activated and verified without exposing the API key.

## Summary of Changes

Added the container-only `claude-deepseek` wrapper with DeepSeek V4 Pro as Opus and the current `deepseek-flash` alias as Sonnet. Changed only the container `c` abbreviation and registered `DEEPSEEK_API_KEY` injection for `api.deepseek.com` in OneCLI reseed configuration.

Verified shell syntax, endpoint/model environment and argument forwarding with a stub, `yj@yolo` and edger builds, offline yolo Home Manager activation, the installed `claude-deepseek --version`, and the interactive Fish abbreviation.

OneCLI did not contain `DEEPSEEK_API_KEY` during verification, so no live DeepSeek API request was made. The host has been built but not switched; after supplying the encrypted key, switch the host and reseed OneCLI before live use.

## Activation

Switched edger and reseeded OneCLI with the supplied DeepSeek key. The installed OneCLI version rejected the legacy per-secret grants route with 404, so the reseed script now uses its native `PUT /api/agents/<agent>/secrets` assignment endpoint with the complete `secretIds` list. A final reseed completed without grant errors.

Verified DeepSeek model listing through yolo with HTTP 200 and two live `claude-deepseek --print` requests through the interactive Fish environment, including one after the final reseed; both returned `ok`. No credential value was exposed.
