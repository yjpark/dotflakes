---
# flakes-crnx
title: Setup Antigravity desktop on macOS and Linux niri hosts
status: in-progress
type: task
priority: normal
created_at: 2026-12-12T15:35:25Z
updated_at: 2026-12-12T15:48:08Z
---

Move Antigravity 2.0 desktop into packs/home/gui/common/ai.nix so both macOS hosts (sora, mbp) and Linux niri hosts get it. On x86_64-darwin (mbp), instantiate via nixpkgs-darwin-intel (26.05) + antigravity overlay since nixos-unstable dropped x86_64-darwin.

## State
_as of 2026-12-13 01:05 CST_
state:       active — mbp switched (app in HM profile, ad-hoc signature warning); sora blocked on expired diag-22221 grant
what:        Deploy Antigravity 2.0 desktop (aa14f27, pushed to yjpark/main) to sora and mbp via diag SSH.
where:       mbp built + switched to aa14f27 cleanly; Antigravity.app is in home-manager-path/Applications. sora has aa14f27 in ~/.flakes but is not switched (grant expired).
decided:     Shared packs/home/gui/common/ai.nix → one module for macOS .app and Linux FHS package.
             x86_64-darwin uses nixpkgs-darwin-intel (26.05) + antigravity overlay → nixos-unstable 26.11 rejects x86_64-darwin.
open:        Upstream Darwin .app fails `codesign -v` ("code has no resources but signature indicates they must be present") and is not linked into /Applications or ~/Applications — verify launch / consider Homebrew cask (flakes-w1lx).
             sora needs a fresh diag grant before `darwin-rebuild switch --flake ~/.flakes#sora`.
next_action: Re-grant diag to sora and switch it; verify Antigravity launch on mbp · who: YJ (grant) / agent (switch)

## Handover
_as of 2026-12-13 01:05 CST · 65149760-a55e-45df-9202-93cb11493375_
stopped:     Puppet controller bd16ac6dfcfa193efbbc78774264e54d366290a72be5b7a440f23567af6d6053 prompt #2 ("ask it to deploy to sora and mbp via diag"). Pushed aa14f27 (+ handoff e0ad49d) to yjpark/main. mbp build + `darwin-rebuild switch --flake ~/.flakes#mbp` succeeded. sora SSH dropped when diag-22221 expired; sora is updated in git but not switched.
do next:     1. Ask YJ/controller to re-grant diag to sora (`diag-22221`), then `cd ~/.flakes && sudo -n darwin-rebuild switch --flake ~/.flakes#sora` and verify Antigravity.app.
             2. On mbp, test launching Antigravity.app from `/nix/store/g6hp9yjs3kbxkwpgfa1slnczs59143l9-google-antigravity2-2.39.0-6460267027103744/Applications/Antigravity.app` (via HM profile); if Gatekeeper rejects it, switch macOS GUI apps to Homebrew cask per flakes-w1lx.
             3. Controller #2 reply sent; record `--seq 2` already done (`bd16ac6d…`). Complete flakes-crnx once sora is switched and launch is confirmed.
established: Both Macs have passwordless sudo over diag SSH and darwin-rebuild.
             GitHub HTTPS needs a proxy on both Macs: sora used `10.0.1.13:21102`; mbp used `http://100.127.0.2:21102` (edger headscale; `10.0.1.13` unreachable from mbp).
gotchas:     mbp's `yjpark` git remote is SSH (publickey fails without agent) — pull via `https://github.com/yjpark/dotflakes.git main` with the proxy.
             Diag grants are temporary and delete `~/.ssh/config.d/diag-*.conf` on expiry; container `yolo` has no direct route to `10.100.0.1:22`.
             Upstream `jacopone/antigravity-nix` ad-hoc signs only `Contents/MacOS/*`, leaving the .app signature invalid (`codesign -v` fails) and no /Applications alias.

## Stages
### 2026-12-13 01:05 CST · implement + deploy
done:     Moved ai.nix to gui/common with mbp overlay fix (aa14f27); pushed; mbp built and switched; sora pulled but grant expired before switch.
decided:  Build on each Mac before switching — caught no errors; switch on mbp took seconds once built.
ruled out: Dropping `antigravity.inputs.nixpkgs.follows` — upstream also pins 26.11; overlay with nixpkgs-darwin-intel is the working path.
where:    packs/home/gui/common/ai.nix, commits aa14f27 + e0ad49d on yjpark/main.
session:  65149760-a55e-45df-9202-93cb11493375

## Summary of Changes

- Moved packs/home/gui/linux/ai.nix -> packs/home/gui/common/ai.nix so Antigravity 2.0 desktop is installed on both macOS (sora, mbp) and Linux niri hosts (edger, a13, pc).
- On x86_64-darwin (mbp), builds via nixpkgs-darwin-intel (26.05) + antigravity overlay because nixos-unstable dropped x86_64-darwin.
- Verified: packs-shareable check, nixpkgs-fmt check, and forced outPath evals for darwinConfigurations.{sora,mbp} and homeConfigurations.{yjpark,yjpark@edger,yjpark@a13,yjpark@pc}. Full Linux derivation build was stopped after stalling on the container's substituter (Linux package unchanged from prior linux/ai.nix).
