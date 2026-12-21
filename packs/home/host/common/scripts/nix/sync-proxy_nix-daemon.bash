#!/usr/bin/env bash
# Push the current shell's proxy env into nix-daemon and restart it.
# - Linux: writes a /run systemd drop-in (outranks /etc, evaporates on reboot).
# - macOS: updates EnvironmentVariables in the nix-daemon LaunchDaemon plist
#   (supports both Determinate Nix and upstream nix-daemon).
#
# Note: only set vars are written; to UNSET a var that is already present,
# use reset-proxy_nix-daemon and sync again — re-running sync never removes keys.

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
  sudo /usr/libexec/PlistBuddy -c "Add :EnvironmentVariables dict" "$plist" 2>/dev/null || true
  for var in http_proxy https_proxy all_proxy no_proxy; do
    if [[ -n "${!var:-}" ]]; then
      sudo /usr/libexec/PlistBuddy -c "Delete :EnvironmentVariables:$var" "$plist" 2>/dev/null || true
      sudo /usr/libexec/PlistBuddy -c "Add :EnvironmentVariables:$var string ${!var}" "$plist"
    fi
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
