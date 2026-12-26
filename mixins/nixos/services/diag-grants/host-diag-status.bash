#!/usr/bin/env bash

# host-diag-status: active diagnosis grants on THIS host + the runbook for
# granting new ones. Exposed as the kudo `host-diag` recipe on pc/edger.

set -u

me=$(hostname)

printf 'host-diag: active grants on %s\n\n' "$me"
diag-grant list
printf '\n'

cat << EOF
runbook (run ON $me):
  1. Grant another host (mesh or external):
       sudo diag-grant yjpark@<host> 1h
     (verifies SSH connectivity immediately and pushes an ephemeral key into yolo)
  2. Grant $me itself for local containers:
       sudo diag-grant self 1h
  3. Inside the container:
       ssh <host>   (or: diag <host>)
  4. When done:
       sudo diag-grant revoke <host|self|all>
  All grants use ephemeral keys in /run (tmpfs): a reboot revokes them all.
EOF
