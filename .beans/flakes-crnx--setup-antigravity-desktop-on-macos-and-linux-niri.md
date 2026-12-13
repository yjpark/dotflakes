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

## State
_as of 2026-12-13 03:55 CST_
state:       completed
what:        Deploy Antigravity 2.0 desktop (aa14f27, pushed to yjpark/main) to sora and mbp via diag SSH.
where:       Both mbp and sora built and switched to aa14f27 cleanly; Antigravity.app 2.39.0 is in each host's home-manager-path/Applications.
decided:     Shared packs/home/gui/common/ai.nix → one module for macOS .app and Linux FHS package.
             x86_64-darwin uses nixpkgs-darwin-intel (26.05) + antigravity overlay → nixos-unstable 26.11 rejects x86_64-darwin.
open:        If Gatekeeper blocks first launch on macOS (upstream ad-hoc signature fails `codesign -v`), track Homebrew cask packaging under [[flakes-w1lx]].
next_action: none

## Stages
### 2026-12-13 03:55 CST · deploy complete
done:     sora re-granted and switched (`darwin-rebuild switch --flake ~/.flakes#sora`); Antigravity.app 2.39.0 verified in HM profile on both sora and mbp.
decided:  Closed deployment; any macOS Gatekeeper/Spotlight packaging fix belongs with Homebrew casks in flakes-w1lx.
where:    packs/home/gui/common/ai.nix, commit aa14f27 on yjpark/main.
session:  65149760-a55e-45df-9202-93cb11493375

### 2026-12-13 01:05 CST · implement + deploy
done:     Moved ai.nix to gui/common with mbp overlay fix (aa14f27); pushed; mbp built and switched; sora pulled but grant expired before switch.
decided:  Build on each Mac before switching — caught no errors; switch on mbp took seconds once built.
ruled out: Dropping `antigravity.inputs.nixpkgs.follows` — upstream also pins 26.11; overlay with nixpkgs-darwin-intel is the working path.
where:    packs/home/gui/common/ai.nix, commits aa14f27 + e0ad49d on yjpark/main.
session:  65149760-a55e-45df-9202-93cb11493375

## Summary of Changes

- Moved packs/home/gui/linux/ai.nix -> packs/home/gui/common/ai.nix so Antigravity 2.0 desktop is installed on both macOS (sora, mbp) and Linux niri hosts (edger, a13, pc).
- On x86_64-darwin (mbp), builds via nixpkgs-darwin-intel (26.05) + antigravity overlay because nixos-unstable dropped x86_64-darwin.
- Verified: packs-shareable check, nixpkgs-fmt check, forced outPath evals for darwinConfigurations.{sora,mbp} and homeConfigurations.{yjpark,yjpark@edger,yjpark@a13,yjpark@pc}, and live `darwin-rebuild switch` on both sora and mbp via diag SSH.
- Known upstream limitation: `jacopone/antigravity-nix` Darwin .app ad-hoc signs only `Contents/MacOS/*` (fails `codesign -v`) and is not aliased into /Applications; if launch is blocked, use a Homebrew cask under flakes-w1lx.
