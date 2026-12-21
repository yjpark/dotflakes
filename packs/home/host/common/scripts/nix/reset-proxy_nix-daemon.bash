#!/usr/bin/env bash
# Remove the proxy override from nix-daemon and restart it, returning
# the daemon to whatever the system config declares (or direct fetch).

set -euo pipefail

if [[ "$(uname -s)" == "Darwin" ]]; then
  if [[ -f /Library/LaunchDaemons/systems.determinate.nix-daemon.plist ]]; then
    label="systems.determinate.nix-daemon"
  elif [[ -f /Library/LaunchDaemons/org.nixos.nix-daemon.plist ]]; then
    label="org.nixos.nix-daemon"
  else
    echo "nix-daemon: no known LaunchDaemon plist found in /Library/LaunchDaemons" >&2
    exit 1
  fi
  plist="/Library/LaunchDaemons/${label}.plist"
  for var in http_proxy https_proxy all_proxy no_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY NO_PROXY; do
    sudo /usr/libexec/PlistBuddy -c "Delete :EnvironmentVariables:$var" "$plist" 2>/dev/null || true
  done
  sudo launchctl bootout "system/$label" 2>/dev/null || true
  for _ in $(seq 1 25); do
    sudo launchctl print "system/$label" >/dev/null 2>&1 || break
    sleep 0.2
  done
  sudo launchctl bootstrap system "$plist"
  show-proxy_nix-daemon
  exit 0
fi

sudo rm -f /run/systemd/system/nix-daemon.service.d/override.conf
sudo systemctl daemon-reload
sudo systemctl restart nix-daemon

show-proxy_nix-daemon
