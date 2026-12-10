#!/usr/bin/env bash

# AuthorizedKeysCommand for yjpark: emit every unexpired diagnosis grant.
# Static laptop keys keep working through the regular authorized_keys file;
# this command only ADDS grant-gated access for the shared agent key, and
# only for user yjpark. No args beyond the username; never fails the lookup —
# an empty result just means "no grant".

set -u

user="${1:-}"
[ "$user" = "yjpark" ] || exit 0

dir=/run/diag-grants.d
[ -d "$dir" ] || exit 0

now=$(date +%s)
for f in "$dir"/*; do
  [ -f "$f" ] || continue
  expiry=$(head -n 1 "$f" 2>/dev/null || true)
  case $expiry in
    ''|*[!0-9]*) continue ;;
  esac
  [ "$now" -lt "$expiry" ] || continue
  tail -n +2 "$f"
done

exit 0
