---
# flakes-s9jm
title: Drop Nushell completely
status: in-progress
type: task
created_at: 2026-12-10T15:03:01Z
updated_at: 2026-12-10T15:03:01Z
---

YJ hasn't used nushell for years; on x86_64-darwin it triggers a long source build of the nushell workspace (incl. nu-mcp). Remove packs/home/common/programs/nushell/ and the nixvim nushell LSP entry.
