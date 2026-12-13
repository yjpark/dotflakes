#!/usr/bin/env bash

# Register Incus NixOS containers' system and user profiles as host GC roots.
# Without this, a manual `nix-collect-garbage` on the host would delete store
# paths that only the container's profiles reference (flakes-f069).

set -euo pipefail

export PATH="/run/current-system/sw/bin:${PATH:-/usr/bin:/bin}"

containers=("$@")
if [ "${#containers[@]}" -eq 0 ]; then
  containers=(yolo)
fi

shopt -s nullglob

for c in "${containers[@]}"; do
  if ! incus info "$c" >/dev/null 2>&1; then
    echo "incus-yolo-gc-roots: container $c not found; skipping" >&2
    continue
  fi

  rootfs=$(incus config get "$c" volatile.rootfs.path 2>/dev/null || true)
  if [ -z "$rootfs" ] || [ ! -d "$rootfs" ]; then
    rootfs="/var/lib/incus/containers/$c/rootfs"
  fi
  if [ ! -d "$rootfs" ]; then
    echo "incus-yolo-gc-roots: rootfs for $c not found; skipping" >&2
    continue
  fi

  roots_dir="/nix/var/nix/gcroots/incus-$c"
  mkdir -p "$roots_dir"

  profiles=(
    "$rootfs/nix/var/nix/profiles/system"
    "$rootfs/nix/var/nix/profiles/default"
    "$rootfs"/home/*/.nix-profile
    "$rootfs"/home/*/.local/state/nix/profiles/*
  )

  seen=()
  for profile in "${profiles[@]}"; do
    [ -L "$profile" ] || [ -e "$profile" ] || continue
    target=$(readlink -f "$profile" 2>/dev/null || true)
    case "$target" in
      /nix/store/*)
        name=$(printf '%s' "${profile#"$rootfs"/}" | tr '/.' '__')
        ln -sfn "$target" "$roots_dir/$name"
        seen+=("$name")
        ;;
    esac
  done

  # Drop roots for profiles that have since been removed inside the container.
  for existing in "$roots_dir"/*; do
    [ -L "$existing" ] || continue
    base=$(basename "$existing")
    keep=0
    for s in "${seen[@]}"; do
      [ "$base" = "$s" ] && keep=1 && break
    done
    [ "$keep" -eq 1 ] || rm -f "$existing"
  done
done
