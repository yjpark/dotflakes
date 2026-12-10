#!/usr/bin/env bash
# Remove the /run proxy override from nix-daemon and restart it, returning
# the daemon to whatever the system config declares (or direct fetch).

set -euo pipefail

sudo rm -f /run/systemd/system/nix-daemon.service.d/override.conf
sudo systemctl daemon-reload
sudo systemctl restart nix-daemon

show-proxy_nix-daemon
