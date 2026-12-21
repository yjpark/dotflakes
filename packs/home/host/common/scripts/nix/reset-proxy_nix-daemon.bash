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
  err=""
  bootstrapped=0
  for _ in $(seq 1 10); do
    if err=$(sudo launchctl bootstrap system "$plist" 2>&1); then
      bootstrapped=1
      break
    fi
    sleep 0.5
  done
  if [[ "$bootstrapped" -ne 1 ]]; then
    echo "$err" >&2
    exit 1
  fi
  show-proxy_nix-daemon
  exit 0
fi

sudo rm -f /run/systemd/system/nix-daemon.service.d/override.conf
sudo systemctl daemon-reload
sudo systemctl restart nix-daemon

show-proxy_nix-daemon
