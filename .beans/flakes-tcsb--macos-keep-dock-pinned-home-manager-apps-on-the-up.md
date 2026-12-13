---
# flakes-tcsb
title: 'macOS: keep Dock-pinned Home Manager apps on the upgraded version'
status: in-progress
type: task
created_at: 2026-12-13T04:10:26Z
updated_at: 2026-12-13T04:10:26Z
---

Re-point Dock persistentApps entries that resolved linkApps symlinks to /nix/store/<hash> to the stable ~/Applications/Home Manager Apps/<App>.app path via dockutil, so copyApps upgrades are picked up.
