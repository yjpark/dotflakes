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
_as of 2026-12-13 00:56 CST_
state:       active — mbp darwin-rebuild build in flight; sora blocked on expired diag-22221 grant
what:        Deploy Antigravity 2.0 desktop (aa14f27, pushed to yjpark/main) to sora and mbp via diag SSH.
where:       Code + evals done and pushed as aa14f27; ~/.flakes fast-forwarded on both sora and mbp; neither switched yet.
decided:     Shared packs/home/gui/common/ai.nix → one module for macOS .app and Linux FHS package.
             x86_64-darwin uses nixpkgs-darwin-intel (26.05) + antigravity overlay → nixos-unstable 26.11 rejects x86_64-darwin.
open:        Does Antigravity.app launch cleanly on macOS after switch (upstream Darwin GUI package is experimental)?
             sora diag grant expired mid-build; needs re-grant from edger before switch.
next_action: Finish mbp darwin-rebuild switch, then re-grant diag to sora and switch it · who: agent

## Handover
_as of 2026-12-13 00:56 CST · 65149760-a55e-45df-9202-93cb11493375_
stopped:     Puppet controller bd16ac6dfcfa193efbbc78774264e54d366290a72be5b7a440f23567af6d6053 prompt #2 ("ask it to deploy to sora and mbp via diag"). Pushed aa14f27 to yjpark/main, pulled into ~/.flakes on both Macs; mbp `darwin-rebuild build --flake ~/.flakes#mbp` (remote PID 33721, bg task bce9ld4cl) still running at handoff; sora SSH dropped when its grant expired.
do next:     1. Check mbp (`ssh diag-22224 'ps -p 33721'`); if build finished/died, run `sudo -n darwin-rebuild switch --flake ~/.flakes#mbp`, then verify `ls /etc/profiles/per-user/yjpark/Applications/Antigravity.app`.
             2. Ask YJ/controller to re-grant diag to sora (`diag-22221`), then `sudo -n darwin-rebuild switch --flake ~/.flakes#sora` and verify the app.
             3. Record `--seq 2` (`kudo-shim puppet state --controller bd16ac6dfcfa193efbbc78774264e54d366290a72be5b7a440f23567af6d6053 --seq 2`) and reply `PUPPET REPLY #2` (`reply-drive-d67777a0-7054-4369-bfd8-7aa128cbc33a-2`); complete flakes-crnx once both Macs are verified.
established: Both Macs have passwordless sudo over diag SSH and darwin-rebuild.
             GitHub HTTPS needs a proxy on both Macs: sora used `10.0.1.13:21102`; mbp used `http://100.127.0.2:21102` (edger headscale; `10.0.1.13` unreachable from mbp).
gotchas:     mbp's `yjpark` git remote is SSH (publickey fails without agent) — pull via `https://github.com/yjpark/dotflakes.git main` with the proxy.
             Diag grants are temporary and delete `~/.ssh/config.d/diag-*.conf` on expiry; container `yolo` has no direct route to `10.100.0.1:22`.

## Stages
### 2026-12-13 00:56 CST · implement + deploy
done:     Moved ai.nix to gui/common with mbp overlay fix (aa14f27); pushed and pulled on sora + mbp; mbp build started.
decided:  Build on each Mac before switching to catch eval/fetch errors safely.
ruled out: Dropping `antigravity.inputs.nixpkgs.follows` — upstream also pins 26.11; overlay with nixpkgs-darwin-intel is the working path.
where:    packs/home/gui/common/ai.nix, commit aa14f27 on yjpark/main.
session:  65149760-a55e-45df-9202-93cb11493375

## Summary of Changes

- Moved packs/home/gui/linux/ai.nix -> packs/home/gui/common/ai.nix so Antigravity 2.0 desktop is installed on both macOS (sora, mbp) and Linux niri hosts (edger, a13, pc).
- On x86_64-darwin (mbp), builds via nixpkgs-darwin-intel (26.05) + antigravity overlay because nixos-unstable dropped x86_64-darwin.
- Verified: packs-shareable check, nixpkgs-fmt check, and forced outPath evals for darwinConfigurations.{sora,mbp} and homeConfigurations.{yjpark,yjpark@edger,yjpark@a13,yjpark@pc}. Full Linux derivation build was stopped after stalling on the container's substituter (Linux package unchanged from prior linux/ai.nix).
