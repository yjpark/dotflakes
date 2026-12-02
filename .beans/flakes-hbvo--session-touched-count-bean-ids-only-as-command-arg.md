---
# flakes-hbvo
title: 'session-touched: count bean ids only as command arguments, not quoted/heredoc text'
status: completed
type: bug
priority: normal
created_at: 2026-12-02T02:24:04Z
updated_at: 2026-12-02T02:24:43Z
---

The SessionEnd recorder over-reports: any bean id inside a `beans update` / `git commit` command counted, including ids in a heredoc or a quoted body. A handoff whose State lists other cases under `open:` flagged all of them (6 beans instead of 1 at work; 5 false "not handed off" banner rows).

Fix (from work bundle `home-fix-pickup-banner-2`, 2026-12-02): count an id only when it is
- an argument of `beans update|create` or a checks command (`checks.py`, `just checks`), outside quotes;
- in the first line of the `git commit -m` message, either `-m '…'` or `-m "$(cat <<'EOF' …)"`.

Heredoc bodies and quoted option values (`--body-append "…"`, `--how '…'`) never count. Edit/Write on `beans/<id>--*.md` is unchanged.

## Todo

- [x] Create this bean
- [x] Patch the Bash branch in `scan()` of `packs/home/common/programs/claude/scripts/session-touched.py` (add `HEREDOC`, `COMMIT_HEREDOC`, `QUOTED`, `COMMIT_MSG` regexes and `bash_ids()`)
- [x] Verify the 5 test cases from the bundle — all 5 pass
- [x] Rebuild `.claude/state/touched.jsonl` by rescanning transcripts with the new scan; drop lines that come back empty (3 kept, 2 changed, 0 dropped)
- [x] Commit code + bean; reply to hub::e00d9979-bcda-4b53-b43c-e2b4e68add07

Unquoted `--parent B` / `--blocked-by B` still counts B — intended, the relationship really changed.

## Summary of Changes

- Ported the `home-fix-pickup-banner-2` patch to `session-touched.py`: added `HEREDOC`, `COMMIT_HEREDOC`, `QUOTED`, `COMMIT_MSG` and `bash_ids()`. The Bash branch now counts an id only as an argument of `beans update|create` / checks commands (outside quotes) or in the first line of a `git commit` message; heredoc bodies and quoted values are dropped first.
- Verified all 5 bundle test cases pass (heredoc body + later update/commit, commit-heredoc subject, quoted `--body-append`, quoted `--how`, read-only command).
- Rebuilt `.claude/state/touched.jsonl` (derived, gitignored): 3 rows kept, 2 changed, 0 dropped; backup at `/tmp/touched.jsonl.bak`. False-positive row `d46e82bc…` went from 4 ids to 1.
- Kinora `--id` branch unchanged.
