---
# flakes-f069
title: Share host /nix/store and nix-daemon with yolo Incus container
status: todo
type: feature
created_at: 2026-12-13T14:54:18Z
updated_at: 2026-12-13T14:54:18Z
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
   incus config device add yolo nix-daemon-socket proxy listen=tcp:127.0.0.1:... or unix disk source=/nix/var/nix/daemon-socket/socket path=/nix/var/nix/daemon-socket/socket
3. Container NixOS config (nixos/containers/yolo/): disable local nix-daemon.socket/service so it doesn't conflict with the bind-mounted host socket; ensure nix.settings.trusted-users matches host; test nix build + nixos-rebuild switch.
4. GC safety: host nix-collect-garbage must not delete yolo's live system/profile paths. Either register yolo's /nix/var/nix/profiles as GC roots on the host (e.g. a host systemd timer running nix-store --add-root for container profiles) or document that host GC -d will break yolo.
5. Restart required: mounting over /nix/store on a running container requires restarting yolo (incus restart yolo), which kills active agent sessions and kudo services.

## Blockers / open questions
- No active diag-grant self on edger (diag edger returns No route to host). Need YJ to run: sudo diag-grant self 1h on edger.
- Restarting yolo kills the running agent session; needs a maintenance window or handoff before restart.
- Alternative to evaluate: host binary cache (mixins/nixos/services/nix-serve.nix already exists) speeds up builds without store/GC coupling, but does not save container disk space.

- [ ] Decide GC-root strategy + confirm maintenance window for yolo restart
- [ ] Obtain diag-grant self on edger
- [ ] Implement host Incus device config + yolo NixOS config
- [ ] Restart yolo and verify builds use host store/daemon
