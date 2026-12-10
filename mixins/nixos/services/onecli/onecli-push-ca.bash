#!/usr/bin/env bash

# Push the OneCLI CA certificate into Incus containers.
# Written to /var/lib/onecli/ca.crt — the container's ingress-ca-bundle.path unit
# watches this path and rebuilds /var/lib/ingress/ca-bundle.crt automatically.
# Run once after launching a new container, or after OneCLI is reset/rotated.
# Usage: onecli-push-ca [container...]  (default: yolo)

set -eu

# color-logging comes from the home pack; run with a plain fallback when
# invoked outside a user shell (systemd, root).
if command -v color-logging >/dev/null 2>&1; then
  # shellcheck disable=SC1090
  source "$(command -v color-logging)"
else
  info()  { printf 'INFO: %s\n' "$*"; }
  warn()  { printf 'WARN: %s\n' "$*" >&2; }
  error() { printf 'ERROR: %s\n' "$*" >&2; }
fi

if [[ $# -eq 0 ]]; then
  CONTAINERS=(yolo)
else
  CONTAINERS=("$@")
fi
CA_PEM=$(curl -sf http://10.100.0.2:10254/api/gateway/ca)

for CONTAINER in "${CONTAINERS[@]}"; do
  if incus list --format json | jq -e --arg n "$CONTAINER" \
      '.[] | select(.name == $n) | select(.status == "Running")' > /dev/null 2>&1; then
    info "Pushing OneCLI CA to $CONTAINER..."
    incus exec "$CONTAINER" -- mkdir -p /var/lib/onecli
    echo "$CA_PEM" | incus file push - "$CONTAINER/var/lib/onecli/ca.crt"
    info "Done: $CONTAINER (ingress-ca-bundle.service will rebuild the bundle)"
  else
    warn "Skipping $CONTAINER (not running)"
  fi
done

# Host copy for the host-side launchers (NODE_EXTRA_CA_CERTS set per-process
# by claude-kimi/claude-deepseek, so the host-wide trust store is untouched).
info "Writing OneCLI CA to /var/lib/onecli/ca.crt on this host ..."
mkdir -p /var/lib/onecli
echo "$CA_PEM" > /var/lib/onecli/ca.crt
info "Done: host"
