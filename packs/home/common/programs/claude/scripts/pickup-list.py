#!/usr/bin/env python3
"""pickup-list: which cases are ready to pick up? A read-only view over the beans' `## State` blocks.

    pickup-list.py            `state: parked|active` beans (not shelved), newest first, plus `state: waiting`
                              beans whose check is overdue or already closed (marked ◆)
    pickup-list.py --waiting  every `state: waiting` bean with the state of its check
    pickup-list.py --shelved  only the shelved ones (bean priority `deferred`)
    pickup-list.py --nostate  beans with a State but no `state:` line (written free-form; fix with the case skill)
    pickup-list.py --all      every open bean that has a State (blocked, waiting, shelved too)
    pickup-list.py --json     the same rows as JSON
    pickup-list.py --brief    one line per case plus the last handoffs (from git), for the SessionStart banner
    pickup-list.py --banner   --brief wrapped as SessionStart hook JSON (systemMessage: shown to YJ, not to the model)

State words: `parked` and `active` wait for YJ; `waiting — <chk-id or w-id>` waits for an event (a reply, a
rollout): the check wakes it, not YJ; shelved (priority `deferred`) = not coming back soon.
A State with no `state:` line is never dropped silently: it is named in the footer.

No store of its own: the beans and checks/log.jsonl are the store. Archive a finished case by completing or
scrapping its bean. Never writes anything.

Global install (~/.claude/scripts): the repo root is the nearest ancestor of the hook's cwd (or the working
directory) holding `.beans.yml`; on a kinora-only repo it says so and --banner stays silent (kinora listing
is not ported yet).
"""

import json
import os
import re
import subprocess
import sys
from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from zoneinfo import ZoneInfo

QUERY = '{ beans(filter:{excludeStatus:["completed","scrapped"]}) { id title status priority updatedAt body } }'


def find_root(start):
    try:
        p = Path(start or os.getcwd()).resolve()
    except Exception:
        return None
    for d in (p, *p.parents):
        if (d / ".beans.yml").is_file() or (d / ".kinora" / "config.styx").is_file():
            return d
    return None


def hook_input():
    """The SessionStart hook payload, when stdin carries one (manual runs fall back to the cwd)."""
    if sys.stdin is None or sys.stdin.isatty():
        return {}
    try:
        data = json.load(sys.stdin)
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def state_block(body):
    m = re.search(r"^## State\s*\n(.*?)(?=^## |\Z)", body or "", re.S | re.M)
    return m.group(1) if m else None


def field(block, name):
    m = re.search(rf"^{name}:\s*(.+?)\s*$", block, re.M)
    return m.group(1) if m else ""


def as_of(block, fallback):
    m = re.search(r"_as of_?\s+(\d{4}-\d{2}-\d{2})(?:\s+(\d{2}:\d{2}))?", block)
    if m:
        return m.group(1) + (" " + m.group(2) if m.group(2) else "")
    return (fallback or "")[:10]


def checks_path(root):
    return root / ".claude" / "scripts" / "checks.py"


def open_checks(root):
    """{check id: (due text, overdue?)} for the open checks; None if the CLI cannot be read."""
    path = checks_path(root)
    try:
        out = subprocess.run([sys.executable, str(path), "list"], capture_output=True, text=True,
                             timeout=20, cwd=root).stdout
    except Exception:
        return None
    found = {}
    for line in out.splitlines():
        m = re.match(r"(chk-[\w-]+)\s+due (\S+)( \(overdue [^)]*\))?", line)
        if m:
            found[m.group(1)] = (m.group(2), bool(m.group(3)))
    return found


def waiting_status(state, checks):
    """('ready'|'waiting', note) for a `waiting` State. A closed or overdue check wakes the case."""
    ids = re.findall(r"\bchk-[\w-]+", state)
    if not ids or checks is None:
        return "waiting", "no check to evaluate" if not ids else "checks unreadable"
    notes, ready = [], False
    for cid in ids:
        if cid not in checks:
            ready = True
            notes.append(f"{cid} is closed")
        elif checks[cid][1]:
            ready = True
            notes.append(f"{cid} is overdue (due {checks[cid][0]})")
        else:
            notes.append(f"{cid} due {checks[cid][0]}")
    return ("ready" if ready else "waiting"), "; ".join(notes)


def recent_handoffs(root, n=3):
    """Bean ids from the newest `handoff: <id>` / `<id>: park` commits, newest first, distinct.
    A `wrapup: <id>` newer than the handoff drops the id (wrapped = not meant to resume)."""
    try:
        out = subprocess.run(["git", "log", "-n", "200", "--format=%aI\t%s"],
                             capture_output=True, text=True, timeout=5, cwd=root).stdout
    except Exception:
        return []
    seen, found = set(), []
    for line in out.splitlines():
        when, _, subj = line.partition("\t")
        m = (re.match(r"(handoff|wrapup): (\w+-\w{4})\b", subj) or re.match(r"(\w+-\w{4}): (park)\b", subj))
        if not m:
            continue
        kind, bid = (m.group(1), m.group(2)) if m.group(1) in ("handoff", "wrapup") else (m.group(2), m.group(1))
        if bid in seen:
            continue
        seen.add(bid)
        if kind != "wrapup":
            found.append((bid, parse_utc(when)))
        if len(found) >= n:
            break
    return found


def closed_at(root):
    """{bean id: newest handoff/wrapup/park commit time}: a touch older than this was handed off."""
    try:
        out = subprocess.run(["git", "log", "-n", "500", "--format=%aI\t%s"],
                             capture_output=True, text=True, timeout=5, cwd=root).stdout
    except Exception:
        return {}
    found = {}
    for line in out.splitlines():
        when, _, subj = line.partition("\t")
        m = re.match(r"(?:handoff|wrapup): (\w+-\w{4})\b", subj) or re.match(r"(\w+-\w{4}): park\b", subj)
        if m and m.group(1) not in found:
            found[m.group(1)] = parse_utc(when)
    return found


SLACK = timedelta(minutes=5)  # State stamps have minute precision; the closing commit lands just after its touch


def not_handed_off(beans, root, days=7):
    """[(bean id, touched at, State as of or '')] for beans a recent session changed (session-touched.py log)
    with no handoff/wrapup/park commit and no State rewrite since. Newest first."""
    log = root / ".claude" / "state" / "touched.jsonl"
    try:
        lines = log.read_text().splitlines()
    except OSError:
        return []
    now, touched = datetime.now(timezone.utc), {}
    for line in lines:
        try:
            for bid, ts in json.loads(line)["touched"].items():
                dt = parse_utc(ts)
                if dt and (now - dt).days < days and (bid not in touched or dt > touched[bid]):
                    touched[bid] = dt
        except (ValueError, KeyError, AttributeError):
            continue
    blocks = {b["id"]: state_block(b.get("body")) for b in beans}
    closed, out = closed_at(root), []
    for bid, dt in touched.items():
        if bid not in blocks:  # completed or scrapped since
            continue
        if closed.get(bid) and closed[bid] + SLACK >= dt:  # the handoff commit itself is logged as a touch
            continue
        stamp = as_of(blocks[bid], "") if blocks[bid] else None
        try:  # a State rewritten (case skill) after the last touch counts as saved; as-of is local time
            if len(stamp) > 10 and datetime.strptime(stamp, "%Y-%m-%d %H:%M").replace(tzinfo=TZ) + SLACK >= dt:
                continue
        except (ValueError, TypeError):
            pass
        out.append((bid, dt, stamp))
    return sorted(out, key=lambda x: x[1], reverse=True)


def brief(beans, checks, root):
    """Short lines: last handoffs, then ready cases, then counts. No bodies, no next_action."""
    rows, waiting, shelved, by_id = [], 0, 0, {}
    for b in beans:
        blk = state_block(b.get("body"))
        state = field(blk, "state") if blk else ""
        if not state:
            continue
        word = (state.split() or [""])[0].lower().strip("—-:")
        wstat, wnote = (waiting_status(state, checks) if word == "waiting" else ("", ""))
        r = {"id": b["id"], "word": word, "as_of": as_of(blk, b.get("updatedAt")), "title": b["title"],
             "wstat": wstat, "wnote": wnote, "shelved": b.get("priority") == "deferred"}
        by_id[b["id"]] = r
        if word not in ("parked", "active", "waiting"):
            continue
        if r["shelved"]:
            shelved += 1
        elif word == "waiting" and wstat != "ready":
            waiting += 1
        else:
            rows.append(r)
    rows.sort(key=lambda r: r["as_of"], reverse=True)

    def desc(r):
        """Short, fixed-vocabulary status: 'parked 4d', 'check overdue 5d', 'check 12-02 09:00', 'wrapped'."""
        if r["word"] == "waiting":
            dues = [checks[c] for c in re.findall(r"\bchk-[\w-]+", r["wnote"]) if checks and c in checks]
            if r["wstat"] == "ready" and not dues:
                return "check closed"
            if dues:
                due, overdue = min(dues)
                dt = parse_utc(due)
                if overdue and dt:
                    return f"check overdue {(datetime.now(timezone.utc) - dt).days}d"
                return f"check {local(dt)}" if dt else "check due"
            return "waiting"
        try:
            age = (date.today() - datetime.strptime(r["as_of"][:10], "%Y-%m-%d").date()).days
            return f'{r["word"]} {age}d' if r["word"] in ("parked", "active") else r["word"]
        except ValueError:
            return r["word"]

    def row(i, status, extra=""):
        return f'  {i:<9} {status:<18} {extra}{short(by_id[i]["title"])}'

    lines = [f"Cases · resume with /pickup <id> · times {datetime.now(TZ).strftime('%Z')}"]
    titles = {b["id"]: b["title"] for b in beans}
    loose = not_handed_off(beans, root)[:5]
    if loose:
        lines.append(" not handed off (session ended without /handoff or /wrapup; State may be stale)")
        for i, dt, stamp in loose:
            status = "no State" if stamp is None else f"State {stamp[5:]}".strip()
            lines.append(f'  {i:<9} {status:<18} {local(dt)}  {short(titles[i])}')
    last = [(i, w) for i, w in recent_handoffs(root) if i in by_id]
    if last:
        lines.append(" last handoffs")
        lines += [row(i, desc(by_id[i]), f"{local(w)}  ") for i, w in last]
    # what needs YJ first: an overdue/closed check, then the rest newest first
    rows.sort(key=lambda r: r["wstat"] != "ready")
    lines.append(" ready" if rows else " ready: none")
    lines += [row(r["id"], desc(r)) for r in rows if r["id"] not in dict(last)]
    tail = [f"{waiting} waiting" if waiting else "", f"{shelved} shelved" if shelved else ""]
    tail = " · ".join(t for t in tail if t)
    if tail:
        lines.append(f" + {tail}: just pickup --waiting | --shelved")
    return "\n".join(lines)


TZ_NAME = os.environ.get("PICKUP_TZ", "Asia/Shanghai")
try:
    TZ = ZoneInfo(TZ_NAME)
except Exception:
    TZ, TZ_NAME = timezone.utc, "UTC"


def parse_utc(text):
    """'2026-12-02T01:00Z' / '2026-12-02T01:00:00+00:00' -> aware datetime, else None."""
    try:
        return datetime.fromisoformat(text.replace("Z", "+00:00"))
    except (ValueError, AttributeError):
        return None


def local(dt):
    return dt.astimezone(TZ).strftime("%m-%d %H:%M") if dt else "?"


def short(title, width=58):
    """Cut at a word boundary, drop a dangling '(…' tail."""
    if len(title) <= width:
        return title
    cut = title[:width].rsplit(" ", 1)[0].rstrip(" ,:;-·(")
    cut = re.sub(r"\s*\([^)]*$", "", cut)
    return cut + "…"


def main():
    args = sys.argv[1:]
    want_all, as_json = "--all" in args, "--json" in args
    only_shelved, only_waiting, only_nostate = "--shelved" in args, "--waiting" in args, "--nostate" in args
    banner = "--banner" in args
    hook = hook_input() if banner else {}
    root = find_root(hook.get("cwd") or os.environ.get("CLAUDE_PROJECT_DIR") or os.getcwd())
    if root is None:
        if banner:
            return 0  # no tracker here: no banner
        print("pickup-list: no .beans.yml or .kinora/config.styx at or above the current directory",
              file=sys.stderr)
        return 1
    if not (root / ".beans.yml").is_file():
        if banner:
            return 0  # kinora listing is not ported yet; the pickup skill reads kinora itself
        print("pickup-list: kinora listing is not ported yet (see the pickup skill)", file=sys.stderr)
        return 1
    try:
        out = subprocess.run(["beans", "query", "--json", QUERY], capture_output=True, text=True, check=True,
                             cwd=root).stdout
        beans = json.loads(out)["beans"]
    except Exception as e:
        if banner:
            return 0  # never break a session start
        print(f"pickup-list: cannot read beans ({e})", file=sys.stderr)
        return 1
    checks = open_checks(root)
    if "--brief" in args or banner:
        text = brief(beans, checks, root)
        print(json.dumps({"systemMessage": text}) if banner else text)
        return 0
    rows, no_state, no_state_line, shelved, waiting = [], 0, [], 0, 0
    for b in beans:
        blk = state_block(b.get("body"))
        if blk is None:
            if b.get("status") == "in-progress":
                no_state += 1
            continue
        state = field(blk, "state")
        if not state:
            no_state_line.append((b["id"], b["title"], b["status"], (b.get("updatedAt") or "")[:10]))
            continue
        word = (state.split() or [""])[0].lower().strip("—-:")
        is_shelved = b.get("priority") == "deferred"
        wstat, wnote = (waiting_status(state, checks) if word == "waiting" else ("", ""))
        if only_shelved:
            if not is_shelved:
                continue
        elif only_waiting:
            if word != "waiting":
                continue
        elif not want_all:
            if word not in ("parked", "active", "waiting"):
                continue
            if is_shelved:
                shelved += 1
                continue
            if word == "waiting" and wstat != "ready":
                waiting += 1
                continue
        when = as_of(blk, b.get("updatedAt"))
        try:
            age = (date.today() - datetime.strptime(when[:10], "%Y-%m-%d").date()).days
        except ValueError:
            age = None
        rows.append({"id": b["id"], "state": state, "as_of": when, "age_days": age, "waiting": wstat,
                     "check_note": wnote, "next_action": field(blk, "next_action"), "title": b["title"],
                     "status": b["status"], "shelved": is_shelved})
    rows.sort(key=lambda r: r["as_of"], reverse=True)
    if only_nostate:
        for i, t, st, upd in sorted(no_state_line, key=lambda x: x[3], reverse=True):
            print(f"{i}  ·  {st}  ·  updated {upd}  ·  {t[:90]}")
        return 0
    if as_json:
        print(json.dumps(rows, ensure_ascii=False, indent=1))
        return 0
    if not rows:
        print("nothing here" if (only_shelved or only_waiting) else "nothing parked or active with a State block")
    for r in rows:
        age = "?" if r["age_days"] is None else f'{r["age_days"]}d'
        mark = "◆ " if r["waiting"] == "ready" else ""
        print(f'{mark}{r["id"]}  ·  {age}  ·  {r["title"][:100]}')
        print(f'    state: {r["state"][:100]}')
        if r["check_note"]:
            print(f'    check: {r["check_note"][:120]}')
        if r["next_action"]:
            print(f'    next:  {r["next_action"][:140]}')
        print()
    if waiting:
        print(f"{waiting} waiting on a check or reply, not due yet: just pickup --waiting")
    if shelved:
        print(f"{shelved} shelved (priority deferred): just pickup --shelved")
    if no_state_line:
        print(f"{len(no_state_line)} beans have a State without a `state:` line (not listed): just pickup --nostate")
    if no_state:
        print(f"{no_state} in-progress beans have no State block (not listed).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
