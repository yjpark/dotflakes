---
# flakes-ibo2
title: Add DSH DeepSeek puppets and Web UI
status: completed
type: task
priority: normal
created_at: 2026-12-18T12:31:33Z
updated_at: 2026-12-18T12:31:39Z
---

## State
_as of 2026-12-18 20:31 CST_
state:       wrapped — merged and deployed
what:        Install DeepSeek Harness on yolo with resumable Kudo puppets and authenticated Web access.
where:       DSH puppets and Web are live on yolo; edger is verified, and pc is built for its next switch.
decided:     Resume one persisted DSH session per Kudo message → shared context without a persistent DSH process.
decided:     Keep Web viewing read-only for puppets → Web replies assign a preset and block headless resume.
next_action: none
aliases:     dsh, DeepSeek Harness, dsh-puppet

## Stages
### 2026-12-18 20:31 CST · wrapup
done:     Installed DSH, added Kudo MCP and puppet integration, deployed Web on edger, and disabled Kimi update preflight.
decided:  Adopt headless-per-message session resume; retain DSH token authentication and provide dsh-web-url.
ruled out: Persistent TUI puppets (the pinned DSH ships no TUI) and unauthenticated bare-URL access.
where:    commit 1f6652d; packs/home/container/ai/dsh.nix, dsh-puppet.py; ingress modules.

## Summary of Changes

- Installed `llm-agents.dsh` and added DeepSeek/OneCLI launchers.
- Added the `dsh-deepseek` Kudo puppet recipe and exact allow rule.
- Added a persistent Kudo mailbox launcher that resumes one DSH headless session per message.
- Configured DSH Web with Kudo MCP, token launch URLs, and dedicated edger/pc ingress routes.
- Added `dsh-web-url [edger|pc]` for authenticated launch links.
- Disabled Kimi Code update checks, background installs, and prompts with `KIMI_CODE_NO_AUTO_UPDATE=1`.
- Verified Home Manager and NixOS builds, live DeepSeek requests, puppet pairing/reply/shutdown, and public Web launch with HTTP 200.
