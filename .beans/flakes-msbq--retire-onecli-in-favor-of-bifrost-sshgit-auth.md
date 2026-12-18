---
# flakes-msbq
title: Retire OneCLI in favor of Bifrost + SSH/git auth
status: todo
type: task
priority: normal
tags:
    - onecli
    - bifrost
created_at: 2026-12-18T03:28:07Z
updated_at: 2026-12-18T03:28:07Z
---

## Goal

Remove OneCLI from edger and pc once the remaining credential paths are replaced or dropped:

- DeepSeek API traffic -> Bifrost DeepSeek provider.
- Git transport auth -> SSH (preferred) or a git credential helper.
- `gh`, Copilot MCP, Context7, and `claude-kimi` -> drop as unused.
- Kimi usage moves to `kimi-code` OAuth instead of `claude-kimi` + `KIMI_API_KEY`.
- Bifrost Relays remain available for any future custom non-LLM HTTP API.

## Current state (2026-12-18)

- Bifrost MCP gateway is live on edger. The hands workspace uses `bifrost-mcp`; the `hands` virtual key exposes Gmail (25 tools), and Gmail OAuth is healthy.
- Live Bifrost has zero LLM providers and zero relays configured. Its model catalog contains 13 DeepSeek provider rows, including `deepseek-flash` (1M input / 393K output), `deepseek-v4-pro` (1M / 384K), `deepseek-v4-flash-0731`, and `deepseek-v3.2`.
- Bifrost has a dedicated DeepSeek provider implementation supporting OpenAI-compatible endpoints, the Responses API, and optional Anthropic-compatible endpoints (`use_anthropic_endpoints`).
- OneCLI still injects:
  - `DEEPSEEK_API_KEY` for `claude-deepseek` and `codex-deepseek`.
  - GitHub tokens (`GH_TOKEN_*`, `GITHUB_TOKEN_*`, GraphQL, Copilot) for git/gh and the Copilot MCP endpoint.
  - `KIMI_API_KEY` for `claude-kimi`.
  - `CONTEXT7_API_KEY`, which is no longer used.
- Container git currently rewrites `git@github.com:` to HTTPS and relies on OneCLI for token injection; `gh`'s credential helper is disabled.
- Bifrost Relays are for non-LLM HTTP APIs with stored credentials, route allowlists, pricing, and logs. They are not for LLM format translation or MCP. Use Providers for DeepSeek and the MCP gateway for GitHub MCP.

## Plan

1. **DeepSeek via Bifrost**
   - Add the DeepSeek provider key to `mixins/nixos/services/bifrost-seed.nix` and `mixins/nixos/services/secrets/bifrost.yaml` via sops.
   - Grant provider access to the launcher virtual key(s), with budgets/rate limits if useful.
   - Point `claude-deepseek` at Bifrost's `/anthropic` endpoint and `codex-deepseek` at Bifrost's `/openai` / Responses endpoint.
   - Verify streaming, tool calling, reasoning, and model aliases, including Claude Code's `[1m]` model names.

2. **Git and GitHub**
   - Prefer SSH keys for git and remove the SSH-to-HTTPS rewrite in `packs/home/container/git.nix`.
   - If HTTPS is needed, wire a git credential helper to a sops-managed token instead.
   - Drop `gh`/Copilot token injection.
   - Add GitHub MCP through Bifrost (`https://api.githubcopilot.com/mcp/`, PAT or OAuth) only if API-level GitHub tools are actually wanted. Use one credential covering both `yjpark` and `edger-dev`, or two Bifrost GitHub MCP clients if scopes must remain separate.

3. **Drop unused paths**
   - Remove Context7 (`CONTEXT7_API_KEY`) from OneCLI secrets and reseed config.
   - Remove `claude-kimi` and `KIMI_API_KEY` from the container/OneCLI setup; use `kimi-code` for Kimi.
   - Leave Bifrost Relays empty for now; configure a relay only when a custom HTTP API needs credential injection.

4. **Decommission OneCLI**
   - Remove the `onecli` Incus container, host imports, firewall/network entries, `mixins/nixos/services/onecli`, `packs/nixos/container/onecli-proxy.nix`, `packs/home/container/onecli-proxy.nix`, CA/profile environment, proxy-auth files, and the `onecli-secrets` sops secret.
   - Keep the container egress proxy so agent containers still reach the internet through host Clash without OneCLI.
   - Update docs/comments that still describe OneCLI as required.

## Acceptance criteria

- `claude-deepseek` and `codex-deepseek` work through Bifrost without OneCLI.
- `git clone`, `git pull`, and `git push` work from yolo without OneCLI.
- Gmail and the hands MCP gateway still work.
- No `onecli` container, proxy environment, CA injection, reseed service, or sops secret remains.
- `claude-kimi`, Context7, and `gh`/Copilot credential paths are removed or explicitly retired.
