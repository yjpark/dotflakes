---
# flakes-crnx
title: Setup Antigravity desktop on macOS and Linux niri hosts
status: completed
type: task
priority: normal
created_at: 2026-12-12T15:35:25Z
updated_at: 2026-12-12T15:48:08Z
---

Move Antigravity 2.0 desktop into packs/home/gui/common/ai.nix so both macOS hosts (sora, mbp) and Linux niri hosts get it. On x86_64-darwin (mbp), instantiate via nixpkgs-darwin-intel (26.05) + antigravity overlay since nixos-unstable dropped x86_64-darwin.

## Summary of Changes

- Moved packs/home/gui/linux/ai.nix -> packs/home/gui/common/ai.nix so Antigravity 2.0 desktop is installed on both macOS (sora, mbp) and Linux niri hosts (edger, a13, pc).
- On x86_64-darwin (mbp), builds via nixpkgs-darwin-intel (26.05) + antigravity overlay because nixos-unstable dropped x86_64-darwin.
- Verified: packs-shareable check, nixpkgs-fmt check, and forced outPath evals for darwinConfigurations.{sora,mbp} and homeConfigurations.{yjpark,yjpark@edger,yjpark@a13,yjpark@pc}. Full Linux derivation build was stopped after stalling on the container's substituter (Linux package unchanged from prior linux/ai.nix).
