#!/usr/bin/env python3
"""session-touched: on SessionEnd, record which cases this session changed, so a bare /clear or exit
without /handoff or /wrapup still shows on the next pickup banner ("not handed off").

    hook (SessionEnd):              reads the hook JSON on stdin, appends one line to <repo>/.claude/state/touched.jsonl
    session-touched.py <transcript> [cwd]  prints what it would record, writes nothing (for testing)

"Changed" means a concrete edit, not a mention: Edit/Write on beans/<id>--*.md, a `beans update|create` or
`checks.py` command with the id as an argument, or a `git commit` whose subject names it. Quoted option
values and heredoc bodies never count (a handoff listing other cases under `open:` is not a change). In a
kinora repo, a
`kinora store ... --id <64hex>` command or a write to that kino's store file. A bean that was only mentioned
or had its State injected by a hook is not recorded (the banner pasted into a prompt would name every case).

The scripts live globally (~/.claude/scripts), so the repo root is resolved from the hook's cwd: the nearest
ancestor holding `.beans.yml` or `.kinora/config.styx`. Nothing is resolved from this file's location.

Gap: work done only in another repo, with no bean edit or notes commit, is not seen. Whether a recorded
bean was handed off afterwards is decided at banner time from git (pickup-list.py), so the log never
needs editing. Never blocks, never prints to the session.
"""

import json
import os
import re
import sys
from pathlib import Path


def find_root(start):
    try:
        p = Path(start or os.getcwd()).resolve()
    except Exception:
        return None
    for d in (p, *p.parents):
        if (d / ".beans.yml").is_file() or (d / ".kinora" / "config.styx").is_file():
            return d
    return None


def beans_id_re(root):
    """(full bean id regex, bare id pattern) for this repo, from .beans.yml (prefix + id_length)."""
    try:
        text = (root / ".beans.yml").read_text()
    except OSError:
        return None

    def get(key, default):
        m = re.search(rf"^\s*{key}:\s*['\"]?([^'\"\s#]+)", text, re.M)
        return m.group(1) if m else default

    prefix = get("prefix", "")
    try:
        n = int(get("id_length", "4"))
    except ValueError:
        n = 4
    if not prefix:
        return None
    core = rf"{re.escape(prefix)}[a-z0-9]{{{n}}}"
    return re.compile(rf"\b{core}\b"), core


HEREDOC = re.compile(r"<<-?\s*(['\"]?)(\w+)\1[^\n]*\n.*?^\s*\2\s*$", re.S | re.M)
COMMIT_HEREDOC = re.compile(r"\bgit commit\b[^\n]*?<<-?\s*(['\"]?)(\w+)\1[^\n]*\n([^\n]*)")
QUOTED = re.compile(r"\"(?:[^\"\\]|\\.)*\"|'[^']*'")
COMMIT_MSG = re.compile(r"\bgit commit\b[^\n;&|]*?-\w*m\s*(\"(?:[^\"\\]|\\.)*\"|'[^']*'|\S+)")


def bash_ids(cmd, idre):
    """Bean ids that a Bash command actually changed, not merely quoted.

    An id counts as an argument of `beans update|create` or a checks command, or in the first line of a
    `git commit` message. Heredoc bodies and quoted values are dropped first, so a bean named in a
    handoff's prose does not look touched.
    """
    ids = []
    for m in COMMIT_HEREDOC.finditer(cmd):          # commit subject from a heredoc message
        ids += idre.findall(m.group(3))
    cmd = HEREDOC.sub("", cmd)                      # then drop every heredoc body
    for m in COMMIT_MSG.finditer(cmd):              # commit subject from -m '…'
        msg = m.group(1).strip("\"'")
        ids += idre.findall(msg.splitlines()[0] if msg else "")
    bare = QUOTED.sub("", cmd)                      # quoted values never count
    for seg in re.split(r"&&|\|\||[;|\n]", bare):
        if re.search(r"\bbeans (update|create)\b|checks\.py|\bjust checks\b", seg):
            ids += idre.findall(seg)
    return ids


def scan(transcript, root):
    """{case id: last ISO timestamp it was changed}, plus the first and last timestamps of the session."""
    beans = beans_id_re(root) if (root / ".beans.yml").is_file() else None
    kinora = (root / ".kinora" / "config.styx").is_file()
    idre = beans[0] if beans else None
    filere = re.compile(rf"/\.?beans/({beans[1]})--") if beans else None
    store_re = re.compile(r"/\.kinora/store/[0-9a-f]{2}/([0-9a-f]{64})\.styxl")
    touched, first, last = {}, None, None
    for line in open(transcript, encoding="utf-8", errors="replace"):
        try:
            o = json.loads(line)
        except ValueError:
            continue
        ts = o.get("timestamp")
        if ts and o.get("type") in ("user", "assistant"):
            first, last = first or ts, ts
        if o.get("type") != "assistant" or o.get("isSidechain"):
            continue
        for c in (o.get("message") or {}).get("content") or []:
            if not isinstance(c, dict) or c.get("type") != "tool_use":
                continue
            inp, ids = c.get("input") or {}, []
            if c.get("name") in ("Edit", "Write", "MultiEdit"):
                path = inp.get("file_path", "")
                m = filere.search(path) if filere else None
                if m:
                    ids = [m.group(1)]
                else:
                    m = store_re.search(path)
                    ids = [m.group(1)] if m and kinora else []
            elif c.get("name") == "Bash":
                cmd = inp.get("command", "")
                if idre:
                    ids = bash_ids(cmd, idre)
                elif kinora:
                    # The concrete write that names a kino is `kinora store ... --id <64hex>`.
                    m = re.search(r"\bkinora store\b[^\n]*?--id\s+([0-9a-f]{64})\b", cmd)
                    ids = [m.group(1)] if m else []
            for i in ids:
                touched[i] = ts
    return touched, first, last


def main():
    if len(sys.argv) > 1:
        transcript = sys.argv[1]
        root = find_root(sys.argv[2] if len(sys.argv) > 2 else os.getcwd())
        if not root:
            sys.exit("session-touched: no .beans.yml or .kinora/config.styx at or above the directory")
        print(json.dumps(scan(transcript, root), indent=1))
        return 0
    try:
        hook = json.load(sys.stdin)
        root = find_root(hook.get("cwd") or os.environ.get("CLAUDE_PROJECT_DIR") or os.getcwd())
        if not root:
            return 0
        touched, first, last = scan(hook["transcript_path"], root)
    except Exception:
        return 0
    if not touched:
        return 0
    log = root / ".claude" / "state" / "touched.jsonl"
    try:
        log.parent.mkdir(parents=True, exist_ok=True)
        with log.open("a") as f:
            f.write(json.dumps({"session": hook.get("session_id"), "reason": hook.get("reason"), "start": first,
                                "end": last, "touched": touched}) + "\n")
    except OSError:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
