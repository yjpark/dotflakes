#!/usr/bin/env bash
# Show the proxy environment nix-daemon runs with, and where each setting
# comes from (systemd drop-in on Linux, LaunchDaemon plist on macOS).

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
  match=$(/usr/libexec/PlistBuddy -c "Print :EnvironmentVariables" "$plist" 2>/dev/null | grep -i "_proxy" || true)
  if [[ -z "$match" ]]; then
    echo "nix-daemon ($label): no proxy environment (direct fetch)"
  else
    echo "# $plist"
    echo "$match"
  fi
  exit 0
fi

match=$(sudo systemctl cat nix-daemon | grep -i "_proxy" || true)
if [[ -z "$match" ]]; then
  echo "nix-daemon: no proxy environment (direct fetch)"
else
  echo "$match"
fi
