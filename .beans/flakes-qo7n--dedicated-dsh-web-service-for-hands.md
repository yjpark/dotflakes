---
# flakes-qo7n
title: Dedicated DSH web service for hands
status: in-progress
type: task
created_at: 2026-12-23T13:47:23Z
updated_at: 2026-12-23T13:47:23Z
---

## Goal
Run a dedicated dsh-web-hands service with the MCP servers from hands/servers.json, isolated DSH_HOME session storage, and dsh-web-urls showing tokened launch URLs for both general and hands services.

## Done when
- dsh-web remains on 3080 and dsh-web-hands listens on 3081 with its own public host and DSH_HOME.
- DSH hands patch is generated from hands/servers.json and includes stdio plus streamable-http servers.
- dsh-puppet selects the hands service only for /home/yj/agents/hands; other cwds use the general service.
- dsh-web-urls prints both current tokened URLs and supports host selection.
- Nix build and generator checks pass; live services show separate storage and hands MCP tools.
