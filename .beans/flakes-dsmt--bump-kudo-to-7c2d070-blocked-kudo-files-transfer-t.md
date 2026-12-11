---
# flakes-dsmt
title: 'Bump kudo to 7c2d070 (blocked: kudo-files transfer test fails in Nix sandbox)'
status: completed
type: task
priority: normal
created_at: 2026-12-11T08:14:35Z
updated_at: 2026-12-11T09:29:22Z
---

nix flake update kudo pins 7c2d070e0918216c39abb573b94f2d4fe3ee3c01, but kudo-0.1.0 fails its own test policy_refuses_meaningless_or_over_broad_roots (crates/kudo-files/tests/transfer.rs:281: accepted over-broad root /home/yj/.config) in the Nix sandbox. flake.lock updated in working tree, not committed/pushed. edger toplevel still fails on the unrelated caddy-src-with-plugins hash mismatch.

## Resolution

kudo fixed at 26adccb8d93ac43b1db4b8a64675cb18f8920fb7 (tests no longer read real HOME). yj@yolo and nixosConfigurations.yolo built cleanly without overrides. Committed as 308f645 and pushed to yjpark.
