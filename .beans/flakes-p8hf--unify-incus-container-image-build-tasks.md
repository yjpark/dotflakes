---
# flakes-p8hf
title: Unify incus container image build tasks
status: completed
type: task
priority: normal
created_at: 2026-04-05T13:32:17Z
updated_at: 2026-12-19T16:42:12Z
---

Replace per-container build-image/build-metadata/build-and-import tasks with a single parameterized task that builds image+metadata and imports directly without staging in images/

## Summary of Changes

Replaced 9 per-container tasks (build-yolo-image, build-yolo-metadata, build-and-import-yolo, and equivalents for spacebot/hermes) with a single `mise run build-container <name>` task.

- Uses `usage` field with KDL `choices` for shell auto-complete (covers all 5 containers)
- Builds metadata + image sequentially, resolves nix store paths directly from `result` symlink
- Pipes both tarballs straight to `incus image import` — no `images/` staging directory needed
- Removed `images/` directory entirely

## Metadata variant fix (2026-12-20)
- Importing `lxc-container.nix` into the base container configuration made its priority-99 rootfs image override the metadata variant, so Incus received a rootfs tarball instead of `metadata.yaml`. The metadata variant now explicitly selects `system.build.metadata` at priority 90.
- Verified distinct metadata/rootfs outputs and completed `mise run build-container yolo`; imported image `8d9cad08b40dc5377adf05f2999389abe1dc852d7200a731c535b6a9f4265425`. The packs-shareable check passes and the running yolo container remains up.
