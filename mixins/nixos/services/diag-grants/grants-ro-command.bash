#!/usr/bin/env bash

# grants-ro's entire interface (forced command AND login shell): report
# whether the CALLER's host currently holds a diagnosis grant here. Read-only,
# self-status only — it never reveals anything about other hosts.
#
# The caller is identified by the ssh connection's source IP (a tailscale
# address), never by key material.

set -u

client_ip=$(awk '{print $1}' <<< "${SSH_CONNECTION:-}")

case $client_ip in
  100.127.*) ;;
  *)
    echo "grants-ro: untrusted source '${client_ip:-unknown}'" >&2
    exit 0
    ;;
esac

me=$(hostname)
f=/run/diag-grants.d/$client_ip

if [ -f "$f" ]; then
  expiry=$(head -n 1 "$f" 2>/dev/null || true)
  if [[ $expiry =~ ^[0-9]+$ ]] && [ "$(date +%s)" -lt "$expiry" ]; then
    echo "GRANTED: $client_ip may diagnose ${me} until $(date -d @"$expiry" '+%Y-%m-%d %H:%M %Z')"
    echo "agent connect: ssh -i ~/.ssh/yolo_diag -o IdentitiesOnly=yes yjpark@${me}"
    exit 0
  fi
fi

echo "NOT granted: $client_ip has no (unexpired) grant on ${me}"
echo "to grant, run ON ${me}:  sudo diag-grant allow <your-host-name> 1h"
echo "current grants on ${me}: sudo diag-grant list"
