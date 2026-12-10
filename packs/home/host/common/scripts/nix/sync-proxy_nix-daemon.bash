#!/usr/bin/env bash
# Push the current shell's proxy env into nix-daemon via a /run drop-in and
# restart it. The /run drop-in outranks /etc and evaporates on reboot — re-run
# this after boot, or accept direct fetching until you do.
#
# Note: only set vars are written; to UNSET a var that is already in the
# drop-in, use reset-proxy_nix-daemon (or edit/remove the drop-in) and sync
# again — re-running sync never removes keys.

set -euo pipefail

override=$(mktemp)
{
  echo "[Service]"
  for var in http_proxy https_proxy all_proxy no_proxy; do
    if [[ -n "${!var:-}" ]]; then
      echo "Environment=\"$var=${!var}\""
    fi
  done
} > "$override"

sudo mkdir -p /run/systemd/system/nix-daemon.service.d/
sudo cp "$override" /run/systemd/system/nix-daemon.service.d/override.conf
rm -f "$override"

sudo systemctl daemon-reload
sudo systemctl restart nix-daemon

show-proxy_nix-daemon
