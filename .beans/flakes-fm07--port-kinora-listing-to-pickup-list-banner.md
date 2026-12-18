---
# flakes-fm07
title: Port kinora listing to pickup-list banner
status: scrapped
type: task
priority: normal
created_at: 2026-12-01T11:00:05Z
updated_at: 2026-12-18T06:04:21Z
---

pickup-list.py --banner is silent in kinora-only repos. session-touched.py now records kinora touches (kinora store --id <hex>, store-file writes), but the banner/listing still needs kinora support: read .kinora/roots/<case root> and the store listing, resolve State per the case skill, skip resolved kinos, and apply the same drop-off rules (handoff/wrapup commit, State stamp, 7 days). Follow-up to flakes-wd2p.


## Resolution
Superseded by flakes-9l9m: kudo now owns the tracker-neutral pickup list, including kinora support, so no separate flakes port is needed.
