---
name: pickup
description: Pick up a parked or active case in a fresh session. `/pickup` lists the cases ready to resume (beans whose State says parked or active, newest first, with next_action); `/pickup <bean-id>` loads that case's State and its latest stage note and starts on next_action. Counterpart of /handoff. Use on "/pickup", "what can I resume", "continue where I left off", "what's parked". Not the built-in /resume, which reopens an old transcript.
---

# pickup — resume a case from its bean, not from a transcript

The counterpart of `handoff`: that skill ends a stage and leaves the case in its bean (`## State` +
`## Stages`); this one starts the next session from it. The bean is the only store.

If a `work.md` sits next to this file, read it before acting: it adds the rules of the machine you are
on (a faster lister, its checks) and wins where the two differ.

## `/pickup` (no argument)

**beans:** where `pickup-list.py` is installed (home dotflakes puts it in `~/.claude/scripts/`), run
`pickup-list.py` — `--waiting` / `--shelved` for those lists — and print its output; it also names the cases a
session changed but did not hand off (its SessionStart banner shows the same). Otherwise read the `## State`
blocks of the open beans (`beans list`, then each candidate's State) and
keep those whose `state:` is parked or active. Print it in your reply (the terminal collapses tool output), newest first, one case per block with the
id and title on the first line and `state:` and `next:` each on their own line, then ask which one to pick up.
Do not read any bean body yet. If the list is empty, say so; do not go looking in other places.

**kinora repo** (`.kinora/config.styx`, see the Trackers table in `case`): read the case root's listing,
skip lines with `status::resolved true`, and for each remaining kino `kinora resolve "<name>" | grep -m2 -E
'^(state|next_action):'`. List those whose state is parked (not shelved) or active; a kino with no State is
not a case yet. Print them the same way.

## `/pickup <bean-id>`

1. Read the State per the Trackers table in `case` (beans: `case-context.py --bean <id>` where installed;
   kinora: `kinora resolve "<name or full id>"`, State is its first section). Start from that, not the
   whole record.
2. Read only the **last** entry under `## Stages` (`beans show <id>`, the bean file or the resolved kino, from the last `### `
   heading), plus anything State lists under `read-next:` or `must-read:`. Nothing else.
3. Say in three lines: the `state`, what was `established` (do not re-derive it), and the `next_action`.
4. Start on `next_action` unless it names someone other than the agent. If `state:` is `blocked`, or the
   State is older than a week, say so before acting and check the evidence it points to first.
5. If the bean has no State block, say so and write one from its log before working (skill `case`).

## Waiting (an event wakes it, not you)

A case that restarts on someone else's reply or a rollout is `state: waiting — <chk-id or w-id>`, with a check
or a watch behind it (`work.md` names the tool, where there is one). The default list hides it.  Never nudge a waiting case: the check is the follow-up.

## Shelving

A case that will not come back soon is **shelved**, not scrapped: a `state: parked — shelved: <wake-up
condition>` line (what restarts it; a check if it has a date), and for a bean also `beans update <id> -p
deferred -s todo`. The default list hides it and ends with a count. Bring it back by rewriting State
(bean: `beans update <id> -p normal`).

## Finishing

The same rules as `case`: rewrite State when the state changes. When the case is done, close it (Trackers
table); that is the archive (`beans archive` only when the user asks). To stop again, run `/handoff`.
