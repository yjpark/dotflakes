---
# flakes-0gmx
title: Add container Claude DeepSeek launcher
status: in-progress
type: feature
created_at: 2026-11-28T15:41:51Z
updated_at: 2026-11-28T15:41:51Z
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

- [ ] Container `c` uses `claude-deepseek`; host `c` and other Claude abbreviations are unchanged.
- [ ] The wrapper selects DeepSeek Opus/Sonnet mappings and forwards arguments.
- [ ] OneCLI reseed knows how to inject `DEEPSEEK_API_KEY` for `api.deepseek.com`.
- [ ] Shell syntax and the `yj@yolo` Home Manager build pass.
- [ ] The installed wrapper is activated and verified without exposing the API key.
