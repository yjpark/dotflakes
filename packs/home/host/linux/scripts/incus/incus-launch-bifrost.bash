#!/usr/bin/env bash

# Launch the Bifrost incus container.
# Bifrost runs at 10.100.0.4:8080 with Podman OCI image maximhq/bifrost:latest.
# Web UI: http://10.100.0.4:8080  (https://bifrost.<host>.yjpark.org)
# MCP:    http://10.100.0.4:8080/mcp

incus launch bifrost bifrost

# Required for podman to run inside the LXC container
incus config set bifrost security.nesting true

# Static IP (referenced by incus-ingress and mixins/nixos/services/bifrost.nix)
incus config device override bifrost eth0 ipv4.address=10.100.0.4
