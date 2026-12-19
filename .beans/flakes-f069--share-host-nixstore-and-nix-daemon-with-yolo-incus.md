---
# flakes-f069
title: Share host /nix/store and nix-daemon with yolo Incus container
status: in-progress
type: feature
priority: normal
created_at: 2026-12-13T14:54:18Z
updated_at: 2026-12-19T16:28:56Z
---

From puppet controller prompt #2: Right now, yolo (the Incus container) has its own separate /nix/store, which takes extra disk space and slows down builds. Set up the yolo Incus container to use the host's nix-daemon and /nix/store to make it faster and save space.

## Investigation (2026-12-13)
- yolo is on NixOS 26.05 (nix 2.34.6); edger host is on NixOS 27.05 (27.05.20261209.a349d4b).
- yolo rootfs (/dev/nvme0n1p2) is 88% full (1.5T used, 205G avail).
- Outbound builds in yolo currently go through OneCLI (10.100.0.1:21102); using the host's nix-daemon moves builds to the host network namespace.

## Required steps on the host (edger)
1. Mount host /nix/store read-only into yolo:
   incus config device add yolo nix-store disk source=/nix/store path=/nix/store readonly=true
2. Expose the host daemon socket:
   incus config device add yolo nix-daemon-socket proxy listen=unix:/nix/var/nix/daemon-socket/socket connect=unix:/nix/var/nix/daemon-socket/socket bind=instance mode=0666
3. Container NixOS config (nixos/containers/yolo/): disable local nix-daemon.socket/service so it doesn't conflict with the bind-mounted host socket; ensure nix.settings.trusted-users matches host; test nix build + nixos-rebuild switch.
4. GC safety: host nix-collect-garbage must not delete yolo's live system/profile paths. Either register yolo's /nix/var/nix/profiles as GC roots on the host (e.g. a host systemd timer running nix-store --add-root for container profiles) or document that host GC -d will break yolo.
5. Restart required: mounting over /nix/store on a running container requires restarting yolo (incus restart yolo), which kills active agent sessions and kudo services.

## Blockers / open questions
- No active diag-grant self on edger (diag edger returns No route to host). Need YJ to run: sudo diag-grant self 1h on edger.
- Restarting yolo kills the running agent session; needs a maintenance window or handoff before restart.
- Alternative to evaluate: host binary cache (mixins/nixos/services/nix-serve.nix already exists) speeds up builds without store/GC coupling, but does not save container disk space.

## Confirmed plan (puppet prompt #4)

- [ ] Sync yolo to same nixpkgs as edger (27.05.20261209.a349d4b) — already the case in current flake eval; switch yolo once current 26.05->27.05 build finishes
- [ ] Host mixin mixins/nixos/services/incus-shared-store: GC-root sync timer + idempotent attach script
- [ ] Container config nixos/containers/yolo/shared-store.nix: mask local nix-daemon socket/service (applied at maintenance-window switch)
- [ ] Update incus-launch-yolo.bash to attach nix-store (ro) + nix-daemon-socket on fresh launches
- [ ] Build/eval yolo with shared-store config, run packs-shareable check, commit + push
- [x] Apply non-disruptive host-side prep on edger (switched edger, GC-root timer active, 111 roots registered; yolo NOT restarted)
- [ ] Maintenance window (YJ go-ahead): attach devices on edger, restart yolo, switch, verify builds hit host store

## Startup fix (2026-12-14)
- The nix-daemon socket `disk` bind mount made LXC abort with `ENXIO`; Unix sockets must use an Incus `proxy` device instead.
- Replaced it with a container-side Unix proxy (`bind=instance`, `mode=0666`) in the live yolo config and the idempotent attach script.
- yolo starts successfully; `/nix/store` is read-only and both root and `yj` can query the host daemon with `nix store info`.
- `mise run build-host` passes on edger.

## Root Nix fix (2026-12-17)
- `mise run _switch-host` failed with `error: remounting "/nix/store" writable: Operation not permitted` from `sudo nix-env`: sudo drops `NIX_REMOTE=daemon`, so root opened the local store against the ro host mount.
- Added `nix.settings.store = "daemon"` to `nixos/containers/yolo/shared-store.nix` so `/etc/nix/nix.conf` applies to root/sudo too.
- Rebuilt and switched yolo; `sudo nix store info` now reports `Store URL: daemon` (Nix 2.35.6).
- [x] Container config nixos/containers/yolo/shared-store.nix: mask local nix-daemon socket/service (applied at maintenance-window switch)

## Declarative system GC root (2026-12-20)
- Host GC had removed yolo's active toplevel, so the shared host store made `/sbin/init` fail with `ENOENT`. Restored 216 paths from the stopped container's private store using `nix copy --no-check-sigs`, refreshed the roots, and started yolo successfully.
- The host shared-store module now pins each configured container's evaluated `system.build.toplevel` as `/nix/var/nix/gcroots/incus-<name>-system` via tmpfiles. This includes the container system closure in the host system closure and removes the timer-only race for the host-evaluated system; the timer still tracks live system and user profiles.
- Verified pc and edger evaluation, both flake checks, pc build and switch, valid direct and profile GC roots, and running host/container systemd states.
