---
# flakes-kjsn
title: Automate edger hub deployment key
status: completed
type: task
priority: normal
created_at: 2026-11-30T06:22:13Z
updated_at: 2026-11-30T06:31:29Z
---

The update-hub job builds successfully but SSH fails with too many authentication failures, and the standard edger user keys are not authorized on the VPS. Configure a dedicated edger deployment key with NIX_SSHOPTS and authorize only its public key for root on hub.yjpark.org. Done when one final manual activation authorizes the key and a subsequent edger Kudo update-hub job completes without interactive authentication; private key contents must never enter logs or commits.
