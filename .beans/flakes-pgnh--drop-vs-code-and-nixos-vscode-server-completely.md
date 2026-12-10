---
# flakes-pgnh
title: Drop VS Code and nixos-vscode-server completely
status: completed
type: task
priority: normal
created_at: 2026-12-10T14:48:42Z
updated_at: 2026-12-10T15:02:52Z
---

YJ no longer uses VS Code. Remove programs/vscode configs, extensions (incl. ms-dotnettools-csharp VSIX downloads), nixos-vscode-server flake input/module, and vscode-related helper scripts.

## Summary of Changes

Removed packs/home/gui/common/vscode/, packs/home/gui/linux/vscode-server.nix, the nixos-vscode-server flake input (+ flake.lock node), and the vscode unfree entries. Enabled darwin systems in flake.nix. Commits 09c0ecd, 9134d02.
