---
# flakes-7thi
title: Deploy Antigravity on niri hosts, switch yolo NixOS, check kudo MCP on macOS
status: completed
type: task
priority: normal
created_at: 2026-12-13T14:43:19Z
updated_at: 2026-12-13T16:44:58Z
---

## Tasks

- [ ] Deploy packs/home/gui/common/ai.nix (Antigravity 2.0 desktop) to a13 via diag
- [ ] Deploy packs/home/gui/common/ai.nix to edger via diag (needs self-grant)
- [ ] Deploy packs/home/gui/common/ai.nix to pc via diag (host offline)
- [x] Build yolo NixOS 27.05 (14jq09wp) + stage boot profile + activate HM with kudo b9e8acd (live switch to dbus-broker deferred to flakes-f069 maintenance window)
- [x] Check kudo MCP (~/.gemini/config/mcp_config.json + kudo-mcp) on sora and mbp and report what's needed

## Summary of Changes

- a13: fast-forwarded ~/.flakes to ab06bf9 (preserving local no-sleep.nix edit), activated HM, verified google-antigravity2-2.39.0.
- edger: ran HM activation via diag (self-grant), verified google-antigravity2-2.39.0 and kudo-shim puppet notify.
- yolo: built NixOS 27.05.20261209.a349d4b (same nixpkgs as edger), staged /nix/var/nix/profiles/system boot profile, and ran _activate-home to install kudo b9e8acd + auto-discovered skills (incl. /kudo-puppet-prompt) live. Live switch-to-configuration blocked by dbus -> dbus-broker change, deferred to the flakes-f069 maintenance-window restart.
- pc: still offline (pc.yjpark.headscale unresolvable); not deployed.
- sora/mbp: audited kudo MCP (neither has ~/.gemini/config/mcp_config.json or kudo-mcp); requirements reported to controller.
