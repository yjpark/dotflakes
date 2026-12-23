---
# flakes-qo7n
title: Dedicated DSH web service for hands
status: in-progress
type: task
priority: normal
created_at: 2026-12-23T13:47:23Z
updated_at: 2026-12-23T14:01:16Z
---

## Goal
Run a dedicated dsh-web-hands service with the MCP servers from hands/servers.json, isolated DSH_HOME session storage, and dsh-web-urls showing tokened launch URLs for both general and hands services.

## Done when
- dsh-web remains on 3080 and dsh-web-hands listens on 3081 with its own public host and DSH_HOME.
- DSH hands patch is generated from hands/servers.json and includes stdio plus streamable-http servers.
- dsh-puppet selects the hands service only for /home/yj/agents/hands; other cwds use the general service.
- dsh-web-urls prints both current tokened URLs and supports host selection.
- Nix build and generator checks pass; live services show separate storage and hands MCP tools.

## Result
- Added dsh-web-hands on 3081 with DSH_HOME=/home/yj/.local/share/dsh-hands and public host hands.edger.yjpark.org; general remains on 3080 under /home/yj/.dsh.
- dsh-puppet selects 3081 for hands and reads that unit's launch token; dsh-web-urls prints both tokened URLs with optional edger/pc host selection.
- Added generated hands DSH MCP patch; flakes passes its runtime path and has no dependency on the private hands repo. Nix build, switch, and just check pass.
- Live hands session list includes its own session and excludes the general test session; the model sees 25 mcp__bifrost__ Gmail tools.
- Added hands_bailian puppet variant pinned to the hands web service; a real spawn paired in 0.82 s and released cleanly.
- Cloudflare reported 401 and VictoriaMetrics/VictoriaLogs fetch failures during optional startup; Bifrost loaded successfully.

## Open
- Public `hands.edger.yjpark.org` ingress is committed but still 404 until edger rebuilds and switches. From yolo, `ssh edger` does not resolve and 10.100.0.1 has no SSH route. Run `cd ~/.flakes && git pull --ff-only && mise run build-host && mise run _switch-host` on edger.
