---
# flakes-slfv
title: codex-deepseek launcher + give Codex Claude's skills and MCPs
status: completed
type: feature
priority: normal
created_at: 2026-12-17T03:54:07Z
updated_at: 2026-12-17T04:02:03Z
---

- [ ] Add codex-deepseek launcher and deepseek Codex profile
- [ ] Link Claude local/kudo/external skills into ~/.codex/skills
- [ ] Give Codex the same MCP servers (kudo, victoriametrics, victorialogs, cloudflare) without making config.toml read-only
- [x] Verify eval/build

## Summary of Changes

- Added `codex-deepseek` (`packs/home/container/scripts/codex-deepseek.bash`): sources OneCLI proxy auth if needed, exports placeholder `DEEPSEEK_API_KEY=onecli-managed`, and runs `codex --profile deepseek`.
- Added `packs/home/container/ai/codex.nix`: Nix-managed `~/.codex/deepseek.config.toml` profile (DeepSeek Responses API, 1M context/786432 compact, `deepseek-v4-pro`) and a home-manager activation merge into the writable `~/.codex/config.toml` that adds Claude's MCP servers (kudo, victoriametrics, victorialogs, cloudflare) and pre-trusts the two puppet recipe cwds while preserving Codex-written trust/state.
- Linked the full Claude skill set (local, kudo, external brainstorming) into `~/.codex/skills`, keeping the Codex edition of `kudo-puppet-enter`.
- Added the `codex-deepseek` variant to yolo's kudo puppet recipes and rules.
- Verified `yj@yolo` eval/build, activated on yolo, and ran an installed `codex-deepseek exec` smoke test (DeepSeek returned OK).
