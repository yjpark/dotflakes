---
# flakes-s9jm
title: Drop Nushell completely
status: completed
type: task
priority: normal
created_at: 2026-12-10T15:03:01Z
updated_at: 2026-12-10T15:07:13Z
---

YJ hasn't used nushell for years; on x86_64-darwin it triggers a long source build of the nushell workspace (incl. nu-mcp). Remove packs/home/common/programs/nushell/ and the nixvim nushell LSP entry.

## Summary of Changes

Removed packs/home/common/programs/nushell/ and the nushell LSP entry in packs/home/common/programs/nixvim/lsp.nix. Eval-verified on edger and x86_64-darwin. Commit 43d1aa7.
