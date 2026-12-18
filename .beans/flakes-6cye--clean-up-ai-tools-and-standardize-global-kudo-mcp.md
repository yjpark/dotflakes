---
# flakes-6cye
title: Clean up AI tools and standardize global Kudo MCP
status: in-progress
type: task
created_at: 2026-12-18T03:50:41Z
updated_at: 2026-12-18T03:50:41Z
---

Approved scope:
- Remove OpenCode, ZeroClaw, agent-browser, Claude Desktop, and the claude-kimi wrapper.
- Remove outdated claude-mcp-add-github and update-claude-skills helpers.
- Keep Claude Code (+ claude-deepseek), Codex (+ codex-deepseek), Kimi Code, and Antigravity CLI/desktop.
- Configure only kudo as the global MCP for every remaining harness and profile; project MCP servers stay in hands or other repositories.
- Make Codex activation prune stale global mcp_servers while preserving unrelated user config.
- Build, activate, and audit live profiles; defer subtle leftovers to follow-up discussion.
