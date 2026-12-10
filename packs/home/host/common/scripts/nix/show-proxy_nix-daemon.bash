#!/usr/bin/env bash
# Show the proxy environment nix-daemon runs with, and where each setting
# comes from (an /etc drop-in from the system config, or a /run override
# written by sync-proxy_nix-daemon — /run wins).

set -euo pipefail

match=$(sudo systemctl cat nix-daemon | grep -i "_proxy" || true)
if [[ -z "$match" ]]; then
  echo "nix-daemon: no proxy environment (direct fetch)"
else
  echo "$match"
fi
