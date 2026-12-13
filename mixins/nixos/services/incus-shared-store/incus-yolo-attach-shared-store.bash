#!/usr/bin/env bash

# Attach the host's read-only /nix/store and nix-daemon socket to an Incus
# NixOS container (default: yolo). Safe to re-run; does not restart the
# container — YJ restarts it during the agreed maintenance window (flakes-f069).

set -euo pipefail

export PATH="/run/current-system/sw/bin:${PATH:-/usr/bin:/bin}"

containers=("$@")
if [ "${#containers[@]}" -eq 0 ]; then
  containers=(yolo)
fi

for c in "${containers[@]}"; do
  if ! incus info "$c" >/dev/null 2>&1; then
    echo "incus-yolo-attach-shared-store: container $c not found" >&2
    exit 1
  fi

  if [ "$(incus config device get "$c" nix-store path 2>/dev/null || true)" != "/nix/store" ]; then
    incus config device remove "$c" nix-store >/dev/null 2>&1 || true
    incus config device add "$c" nix-store disk \
      source=/nix/store path=/nix/store readonly=true
    echo "added nix-store (read-only) to $c"
  fi

  if [ "$(incus config device get "$c" nix-daemon-socket path 2>/dev/null || true)" != "/nix/var/nix/daemon-socket/socket" ]; then
    incus config device remove "$c" nix-daemon-socket >/dev/null 2>&1 || true
    incus config device add "$c" nix-daemon-socket disk \
      source=/nix/var/nix/daemon-socket/socket path=/nix/var/nix/daemon-socket/socket
    echo "added nix-daemon-socket to $c"
  fi

  echo "NOTE: restart $c ('incus restart $c') to apply the mounts, then switch its NixOS config."
done
