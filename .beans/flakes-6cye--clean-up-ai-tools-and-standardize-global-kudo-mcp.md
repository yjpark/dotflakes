---
# flakes-6cye
title: Clean up AI tools and standardize global Kudo MCP
status: completed
type: task
priority: normal
created_at: 2026-12-18T03:50:41Z
updated_at: 2026-12-18T03:59:16Z
---

Approved scope:
- Remove OpenCode, ZeroClaw, agent-browser, Claude Desktop, and the claude-kimi wrapper.
- Remove outdated claude-mcp-add-github and update-claude-skills helpers.
- Keep Claude Code (+ claude-deepseek), Codex (+ codex-deepseek), Kimi Code, and Antigravity CLI/desktop.
- Configure only kudo as the global MCP for every remaining harness and profile; project MCP servers stay in hands or other repositories.
- Make Codex activation prune stale global mcp_servers while preserving unrelated user config.
- Build, activate, and audit live profiles; defer subtle leftovers to follow-up discussion.



## Completion (2026-12-18)
- Removed OpenCode, ZeroClaw, agent-browser, Claude Desktop, claude-kimi (launcher, Fish cm abbreviation, yolo puppet variant), claude-mcp-add-github, and update-claude-skills.
- Removed the claude-desktop flake input; remaining tools are Claude Code (+ claude-deepseek), Codex (+ codex-deepseek), Kimi Code, and Antigravity CLI/desktop.
- Global MCP is kudo-only for every remaining configured harness. Host Kimi now receives the same kudo config as yolo; Codex DeepSeek receives kudo too.
- Codex activation replaces mcp_servers instead of preserving stale entries. Temporary merge test verified pruning, unrelated-setting preservation, and idempotence.
- Built yj@yolo and yjpark@pc; activated and audited yj@yolo and yjpark@edger. All live global MCP checks show only kudo; retired commands are absent; kudo-node is active.
- packs-shareable and diag-grants checks build. nix flake check still stops at packages.x86_64-linux.docs because of its existing impure /nix/store/docs path.

## Follow-up candidates
- Other host profiles were not live-activated because their short SSH names did not resolve from yolo; their declarative configuration is updated.
- Historical/active beans for removed tools (ZeroClaw setup, claude-kimi auth/context work) need triage.
- OneCLI credentials/helpers are tracked separately in flakes-msbq.
- install-ccline remains an imperative npm-global statusline helper; bifrost-mcp remains in the common pack for all profiles.
