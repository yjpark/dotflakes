---
# flakes-w28g
title: 'Fix zz zellij session name: ''/'' is invalid in session names'
status: completed
type: bug
priority: normal
created_at: 2026-12-10T15:07:00Z
updated_at: 2026-12-10T15:07:13Z
---

zz used 'zellij attach --create (hostname)/(basename $PWD)', which zellij rejects because session names cannot contain '/'. Use '<host>-<project>' via zellij_project_name instead.

## Summary of Changes

Changed zz in packs/home/common/programs/fish/init/zellij.fish to use '<host>-<project>' (via zellij_project_name) instead of '<host>/<basename $PWD>'. Verified with a mocked zellij in fish: 'zellij attach --create yolo-flakes'.
