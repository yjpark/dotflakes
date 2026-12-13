---
# flakes-tcsb
title: 'macOS: keep Dock-pinned Home Manager apps on the upgraded version'
status: in-progress
type: task
created_at: 2026-12-13T04:10:26Z
updated_at: 2026-12-13T04:10:26Z
---

Re-point Dock persistentApps entries that resolved linkApps symlinks to /nix/store/<hash> to the stable ~/Applications/Home Manager Apps/<App>.app path via dockutil, so copyApps upgrades are picked up.

## State
_as of 2026-12-13 12:24 CST_
state:       active — mbp verified; sora switch (c238dab) in flight (remote PID 71943, bg task buw0c00hi)
what:        Keep Dock-pinned Home Manager apps on the upgraded version by re-pointing /nix/store Dock tiles to the stable copyApps path.
where:       packs/home/gui/darwin/dock.nix committed + pushed as c238dab; deployed and verified on mbp (0 store-pinned Dock entries); sora switch running ~12 min.
decided:     Use copyApps' stable ~/Applications/Home Manager Apps/<App>.app path + idempotent dockutil relink after copyApps → old linkApps tiles stored versioned /nix/store paths.
open:        Is sora's switch (PID 71943 / buw0c00hi) stuck on a slow fetch/build of dockutil for aarch64-darwin?
             Controller prompt #5 not yet replied to (needs `--seq 5` + PUPPET REPLY #5 once sora finishes).
next_action: Check sora switch buw0c00hi, then reply PUPPET REPLY #5 to controller bd16ac6d… · who: agent

## Handover
_as of 2026-12-13 12:24 CST · 65149760-a55e-45df-9202-93cb11493375_
stopped:     Puppet controller bd16ac6dfcfa193efbbc78774264e54d366290a72be5b7a440f23567af6d6053 prompt #5 (Dock apps stuck on old version after upgrade). Committed + pushed c238dab, pulled on mbp + sora; mbp switch verified (relinkDockApps ran, 0 store-pinned entries); sora `darwin-rebuild switch --flake ~/.flakes#sora` (PID 71943, bg task buw0c00hi) still running at 12m.
do next:     1. Check `ssh diag-22221 'ps -p 71943'` or bg output `/tmp/claude-1000/-home-yj-agents-flakes/65149760-a55e-45df-9202-93cb11493375/tasks/buw0c00hi.output`; re-run `sudo -n darwin-rebuild switch --flake ~/.flakes#sora` if the SSH dropped.
             2. Verify on sora: `dockutil --list` shows 0 persistentApps with `/nix/store/`.
             3. Complete flakes-tcsb, run `kudo-shim puppet state --controller bd16ac6dfcfa193efbbc78774264e54d366290a72be5b7a440f23567af6d6053 --seq 5`, and send `PUPPET REPLY #5` (id `reply-drive-d67777a0-7054-4369-bfd8-7aa128cbc33a-5`).
established: Cause on mbp: Dock tiles for Obsidian and kitty stored `file:///nix/store/<hash>-...` because linkApps symlinks were resolved at pin time.
             `dockutil --add "$HOME/Applications/Home Manager Apps/<App>.app" --replacing "<App>" --no-restart` + `killall Dock` re-points tiles in place; stable path means future copyApps upgrades are picked up automatically (restart app to run new binary).
gotchas:     Manually re-pointed mbp's Obsidian + kitty before writing dock.nix, so mbp's activation run was a no-op; sora's first dockutil build on aarch64-darwin may take several minutes.

## Stages
### 2026-12-13 12:24 CST · implement + deploy
done:     Added packs/home/gui/darwin/dock.nix (relinkDockApps via dockutil), committed + pushed c238dab; verified on mbp; sora switch in progress.
decided:  Rewrite only persistentApps tiles pointing at file:///nix/store/* whose label matches a copied Home Manager app.
ruled out: Managing the whole Dock via system.defaults.dock.persistent-apps — would wipe manually pinned Dock items on every switch.
where:    packs/home/gui/darwin/dock.nix, commit c238dab on yjpark/main.
session:  65149760-a55e-45df-9202-93cb11493375
