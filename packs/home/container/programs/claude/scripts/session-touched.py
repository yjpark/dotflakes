#!/usr/bin/env python3
"""session-touched: on SessionEnd (Ctrl-D, /exit, /clear), record which beans this session changed and
commit + push those bean files, so ending a session needs no /handoff or /wrapup (yj-xpkp, 4 Dec 2026).
The State itself was already rewritten by the model: case-nudge.py blocks a Stop until it is.

Installed to ~/.claude/scripts/ by home-manager; the SessionEnd hook entry lives in the settings of
whatever installs it. The beans root is the nearest directory at or above the session cwd that
holds a `.beans.yml`, and that file's `path` says where the bean files live (e.g. beans/ or
.beans/). Where there is none (a machine without beans), nothing is recorded or committed: the
script only writes the brief below, with the repo root taken from the nearest `.git`.

    hook (SessionEnd):              reads the hook JSON on stdin, appends one line to .claude/state/touched.jsonl
                                    (the cc-panel's recent sessions), then commits the touched, still-dirty
                                    beans/<id>--*.md files only (`git commit -- <paths>`) and pushes detached
    session-touched.py <transcript> prints what it would record, writes and commits nothing (for testing)

"Changed" means a concrete edit, not a mention: Edit/Write on beans/<id>--*.md, a `beans update|create` or
`checks.py` command naming the id, or a `git commit` whose subject leads with it (`yj-xxxx: …`,
`handoff: yj-xxxx …`); an id mentioned later in the subject does not count (fixed 2 Dec: a pickup-list
fix whose subject said "(yj-e78f handoff was missing)" flagged yj-e78f as not handed off). A bean that was only mentioned
or had its State injected by a hook is not recorded (the banner pasted into a prompt would name every case).
Gap: work done only in another repo, with no bean edit or commit, is not seen.

The commit subject (`beans: <ids> (session end)`) means nothing to any script: the bean file is the
store. A session that touched no bean writes and commits nothing. Never blocks, never prints: the short
brief it leaves in $XDG_RUNTIME_DIR/cc-brief/<pts> is printed by fish after `claude` exits.
"""

import fcntl
from datetime import datetime, timedelta, timezone
import json
import os
import re
import subprocess
import sys
from pathlib import Path

# Set in main() from the hook payload's cwd; the __file__-based value is the fallback for a
# run from inside the repo and for test mode.
ROOT = Path(__file__).resolve().parent.parent.parent


def find_root(start):
    """The nearest directory at or above `start` holding a `.beans.yml`, or None."""
    p = Path(start or os.getcwd()).expanduser().resolve()
    for d in (p, *p.parents):
        if (d / ".beans.yml").exists():
            return d
    return None


def find_git_root(start):
    """The nearest directory at or above `start` holding a `.git`, else `start` itself: the brief's
    repo root where there are no beans."""
    p = Path(start or os.getcwd()).expanduser().resolve()
    for d in (p, *p.parents):
        if (d / ".git").exists():
            return d
    return p


# False where no `.beans.yml` is found (set in main): then scan() records no beans, nothing is
# committed, and the brief has no case section.
HAS_BEANS = True


def beans_cfg():
    """`path` and `prefix` from the root's `.beans.yml` (defaults: beans, yj-)."""
    cfg = {"path": "beans", "prefix": "yj-"}
    try:
        lines = (ROOT / ".beans.yml").read_text().splitlines()
    except OSError:
        return cfg
    in_beans = False
    for line in lines:
        if line and not line[0].isspace():
            in_beans = line.strip().startswith("beans:")
            continue
        if in_beans:
            m = re.match(r"^\s+(path|prefix):\s*['\"]?([^'\"\s]+)", line)
            if m:
                cfg[m.group(1)] = m.group(2)
    return cfg


def prefix():
    return beans_cfg()["prefix"]


def beans_dir():
    return beans_cfg()["path"]


HEREDOC = re.compile(r"<<-?\s*(['\"]?)(\w+)\1[^\n]*\n.*?^\s*\2\s*$", re.S | re.M)
COMMIT_HEREDOC = re.compile(r"\bgit commit\b[^\n]*?<<-?\s*(['\"]?)(\w+)\1[^\n]*\n([^\n]*)")
QUOTED = re.compile(r"\"(?:[^\"\\]|\\.)*\"|'[^']*'")
COMMIT_MSG = re.compile(r"\bgit commit\b[^\n;&|]*?-\w*m\s*(\"(?:[^\"\\]|\\.)*\"|'[^']*'|\S+)")


def lead_ids(subject, idre):
    """Ids the commit is about: the run of ids opening the subject, after an optional `word:` tag."""
    toks = subject.replace(",", " ").split()
    if toks and toks[0].endswith(":") and not idre.fullmatch(toks[0][:-1]):
        toks = toks[1:]
    ids = []
    for t in toks:
        core = t.rstrip(":")
        if not idre.fullmatch(core):
            break
        ids.append(core)
        if t.endswith(":"):
            break
    return ids


def bash_ids(cmd, idre, commits=True):
    """Bean ids a Bash command changed: the arguments of `beans update|create` and `checks` commands, and
    the subject line of a `git commit -m`. Heredoc bodies and quoted option values (a State or body text
    naming other beans) do not count: a handoff's State lists other cases under open: (fixed 2 Dec)."""
    ids = []
    for m in COMMIT_HEREDOC.finditer(cmd) if commits else ():
        ids += lead_ids(m.group(3), idre)
    cmd = HEREDOC.sub("", cmd)
    for m in COMMIT_MSG.finditer(cmd) if commits else ():
        msg = m.group(1).strip("\"'")
        ids += lead_ids(msg.splitlines()[0], idre) if msg else []
    bare = QUOTED.sub("", cmd)
    for seg in re.split(r"&&|\|\||[;|\n]", bare):
        if re.search(r"\bbeans (update|create)\b|checks\.py|\bjust checks\b", seg):
            ids += idre.findall(seg)
    return ids


def scan(transcript, commits=True):
    """{bean id: last ISO timestamp it was changed}, plus the first and last timestamps of the session.
    commits=False leaves out `git commit` subjects: a commit records a bean, it does not change it
    (case-nudge.py uses that to tell a State rewrite from later work)."""
    core = rf"{re.escape(prefix())}[a-z0-9]{{4}}"
    idre, filere = re.compile(rf"\b{core}\b"), re.compile(rf"/{re.escape(beans_dir())}/({core})--")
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
            if not HAS_BEANS:
                continue
            if c.get("name") in ("Edit", "Write", "MultiEdit"):
                m = filere.search(inp.get("file_path", ""))
                ids = [m.group(1)] if m else []
            elif c.get("name") == "Bash":
                ids = bash_ids(inp.get("command", ""), idre, commits)
            for i in ids:
                touched[i] = ts
    return touched, first, last


def main():
    global ROOT, HAS_BEANS
    if len(sys.argv) > 2 and sys.argv[1] == "--summarize":
        summarize(sys.argv[2])
        return 0
    if len(sys.argv) > 1:
        ROOT = find_root(os.getcwd()) or ROOT
        print(json.dumps(scan(sys.argv[1]), indent=1))
        return 0
    try:
        hook = json.load(sys.stdin)
        cwd = hook.get("cwd") or os.environ.get("CLAUDE_PROJECT_DIR") or os.getcwd()
        ROOT = find_root(cwd)
        if ROOT is None:                # not a beans repo: no beans to record or commit, the brief still runs
            HAS_BEANS = False
            ROOT = find_git_root(cwd)
        touched, first, last = scan(hook["transcript_path"])
    except Exception:
        return 0
    # Two SessionEnd entries can name this script (a repo's project settings and the global
    # settings.json); settle each session once. O_EXCL is the atomic test-and-set. The key
    # carries the transcript size, not just the id, because `claude -r` resumes an id: a later
    # end of the grown transcript must run again.
    try:
        try:
            size = os.stat(hook.get("transcript_path") or "").st_size
        except OSError:
            size = 0
        marker = brief_dir() / f".{hook.get('session_id') or 'no-session'}-{size}.ended"
        marker.parent.mkdir(parents=True, exist_ok=True)
        os.close(os.open(marker, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600))
    except FileExistsError:
        return 0
    except OSError:
        pass                        # no writable runtime dir: run anyway, a duplicate is harmless
    sha = None
    if touched:
        log = ROOT / ".claude" / "state" / "touched.jsonl"
        log.parent.mkdir(parents=True, exist_ok=True)
        with log.open("a") as f:
            f.write(json.dumps({"session": hook.get("session_id"), "reason": hook.get("reason"), "start": first,
                                "end": last, "touched": touched}) + "\n")
        sha = commit_beans(sorted(touched))
    try:
        write_brief(hook, touched, sha)
    except Exception:
        pass
    return 0


def session_tty():
    """The pts the Claude TUI runs on: hooks have no controlling terminal, so walk up the parents until a
    process's stdin is a pts. Its name keys the brief file the shell prints after `claude` returns."""
    pid = os.getppid()
    for _ in range(8):
        try:
            tty = os.readlink(f"/proc/{pid}/fd/0")
        except OSError:
            tty = ""
        if tty.startswith("/dev/pts/"):
            return tty[len("/dev/"):].replace("/", "-")
        try:
            pid = int(open(f"/proc/{pid}/stat").read().rsplit(")", 1)[1].split()[1])
        except (OSError, ValueError, IndexError):
            return None
        if pid <= 1:
            return None
    return None


WIDTH = 100
CST = timezone(timedelta(hours=8))


def _wrap(label, text, width=WIDTH):
    """'  label    text…' wrapped under itself, at most 3 lines."""
    import textwrap
    lines = textwrap.wrap(text, width - 13) or [""]
    if len(lines) > 3:
        lines = lines[:3]
        lines[-1] = lines[-1][: width - 16] + " …"
    pad = " " * 13
    return [f"  {label:<10} {lines[0]}"] + [pad + l for l in lines[1:]]


def _checks_due():
    """{chk id: 'due 12-11 17:00' or 'due … (overdue …)'} for the open checks; {} if unreadable."""
    try:
        out = subprocess.run([sys.executable, str(ROOT / ".claude/scripts/checks.py"), "list"], cwd=ROOT,
                             capture_output=True, text=True, timeout=5).stdout
    except Exception:
        return {}
    found = {}
    for line in out.splitlines():
        m = re.match(r"(chk-[\w-]+)\s+due (\S+)( \(overdue [^)]*\))?", line)
        if m:
            try:
                due = datetime.fromisoformat(m.group(2).replace("Z", "+00:00")).astimezone(CST).strftime("%m-%d %H:%M")
            except ValueError:
                due = m.group(2)
            found[m.group(1)] = f"due {due}" + (m.group(3) or "")
    return found


def case_block(bid, stale, checks):
    """A few lines per case from its bean file: title, status, state, next, checks."""
    files = list((ROOT / beans_dir()).glob(f"{bid}--*.md"))
    if not files:
        return [f"{bid} · (no bean file)"]
    text = files[0].read_text(errors="replace")
    head = lambda k: (re.search(rf"^{k}:\s*(.+)$", text, re.M) or [None, ""])[1].strip().strip("'\"")
    block = (re.search(r"^## State\s*\n(.*?)(?=^## |\Z)", text, re.S | re.M) or [None, ""])[1]
    fld = lambda k: (re.search(rf"^(?:[-*]\s+)?{k}:\s*(.+?)\s*$", block, re.M) or [None, ""])[1]
    state, nxt = fld("state"), fld("next_action")
    word = (state.split() or [""])[0].lower().strip("—-:.,;")
    status = head("status")
    if status in ("completed", "scrapped"):
        kind = status
    elif nxt.lower().startswith("none") or word == "wrapped":
        kind = "done · off the pickup list"
    elif word == "waiting":
        kind = "waiting on a check"
    elif not block:
        kind = "no State block"
    else:
        kind = "open · on the pickup list"
    as_of = (re.search(r"_as of_?\s+(\d{4}-\d{2}-\d{2} \d{2}:\d{2})", block) or [None, ""])[1]
    lines = [f"{bid} · {head('title')}"]
    lines += _wrap("status", f"{kind} (bean {status})" + (f" · State as of {as_of[5:]}" if as_of else ""))
    if stale:
        lines += _wrap("⚠", "State is older than this session's last edit: next session, check it first")
    if state:
        lines += _wrap("state", state)
    if nxt and not nxt.lower().startswith("none"):
        lines += _wrap("next", nxt)
    ids = sorted(set(re.findall(r"\bchk-[\w-]+", block)))
    if ids:
        lines += _wrap("checks", " · ".join(f"{c} {checks.get(c, 'closed')}" for c in ids))
    return lines


def _session_title(transcript):
    try:
        data = open(transcript, "rb").read()
    except OSError:
        return ""
    i = data.rfind(b'"customTitle":"')
    if i < 0:
        return ""
    end = data.find(b'"', i + 15)
    return data[i + 15:end].decode("utf-8", "replace") if end > 0 else ""


def recap(transcript):
    """What the session did, from its transcript and git, no model: the prompts YJ typed, the commits its
    own `git commit` commands made (in any repo; another session's commits do not match), the files it
    edited per repo, and the head of its last real reply."""
    prompts, cmds, edited, last_reply = [], [], [], ""
    for line in open(transcript, encoding="utf-8", errors="replace"):
        try:
            o = json.loads(line)
        except ValueError:
            continue
        if o.get("isSidechain"):
            continue
        content = (o.get("message") or {}).get("content")
        if o.get("type") == "user" and not o.get("isMeta"):
            kind = (o.get("origin") or {}).get("kind")
            text = content if isinstance(content, str) else "\n".join(
                c.get("text", "") for c in content or [] if isinstance(c, dict) and c.get("type") == "text")
            if kind not in (None, "human") or not text.strip():
                continue
            m = re.search(r"<command-name>(/[\w:-]+)</command-name>.*?(?:<command-args>(.*?)</command-args>)?", text, re.S)
            if m:
                text = f"{m.group(1)} {m.group(2) or ''}".strip()
            elif text.lstrip().startswith("<"):
                continue
            prompts.append(" ".join(text.split()))
        elif o.get("type") == "assistant":
            for c in content or []:
                if not isinstance(c, dict):
                    continue
                if c.get("type") == "text" and c.get("text", "").strip() not in ("", "."):
                    last_reply = c["text"]
                elif c.get("type") == "tool_use":
                    inp = c.get("input") or {}
                    if c.get("name") == "Bash":
                        cmds.append(inp.get("command", ""))
                    elif c.get("name") in ("Edit", "Write", "MultiEdit") and inp.get("file_path"):
                        edited.append(inp["file_path"])
    # repos: where files were edited, where commands cd'd, and this root
    roots = {ROOT}
    for path in edited + [m for c in cmds for m in re.findall(r"\bcd\s+(~?/[^\s;&|]+)", c)]:
        d = Path(os.path.expanduser(path))
        for cand in [d, *d.parents]:
            if (cand / ".git").exists():
                roots.add(cand)
                break
    blob = "\n".join(cmds)
    commits = []
    for root in sorted(roots):
        if "git commit" not in blob:
            break
        try:
            out = subprocess.run(["git", "log", "-n", "60", "--since=2 days ago", "--format=%h %s"], cwd=root,
                                 capture_output=True, text=True, timeout=5).stdout
        except Exception:
            continue
        for line in out.splitlines():
            sha, _, subj = line.partition(" ")
            if len(subj) >= 12 and subj[:60] in blob:
                commits.append((root, sha, subj))
    for root, sha, _subj in commits:
        try:
            out = subprocess.run(["git", "show", "--name-only", "--format=", sha], cwd=root,
                                 capture_output=True, text=True, timeout=5).stdout
        except Exception:
            continue
        edited += [str(root / n) for n in out.split()]
    files = {}
    for f in dict.fromkeys(edited):
        root = next((r for r in sorted(roots, key=lambda r: -len(str(r))) if f.startswith(str(r) + "/")), None)
        name = Path(f).name
        if Path(f).parent.name == beans_dir():
            name = name.split("--")[0]                      # a bean: its id
        elif name in ("SKILL.md", "default.nix", "README.md", "work.md", "__init__.py"):
            name = f"{Path(f).parent.name}/{name}"
        if name not in files.setdefault(root.name if root else "other", []):
            files[root.name if root else "other"].append(name)
    return prompts, commits[::-1], files, last_reply


# List prices, $/MTok: in, out, cache_read, cache_write_5m, cache_write_1h (same table as
# ~/.claude/scripts/claude-cost-by-day.py). Claude rows are Anthropic list prices; deepseek/ergo rows are
# gateway model-metadata pricing (fetched 2026-12-10): deepseek-v4p1-flash-1017
# (0.3, 1.2, 0.006) and global.amazon.ergo-1.0 (1, 3, 0.03); neither has a cache-write price, so 0 there.
# DeepSeek transcripts do carry cache reads; Ergo's do not (cache_read 0), so its $ is in+out only.
PRICES = {
    "opus": (4, 20, 0.20, 5, 8),
    "sonnet": (2, 10, 0.10, 2.5, 4),
    "haiku": (0.1, 0.5, 0.01, 0.125, 0.2),
    "fable": (8, 40, 0.20, 10, 16),
    "deepseek-v4p1-flash": (0.3, 1.2, 0.006, 0, 0),
    "ergo": (1, 3, 0.03, 0, 0),
}


def _price_family(model):
    """The PRICES key for a model id. Claude ids carry a claude-<fam> marker; the others match by name."""
    for fam in ("deepseek-v4p1-flash", "ergo"):
        if fam in (model or ""):
            return fam
    for fam in PRICES:
        if f"claude-{fam}" in (model or ""):
            return fam
    return None


def _model_name(raw):
    """Short model id: provider routing prefixes dropped (global.amazon.ergo-1.0 -> ergo)."""
    for prefix in ("global.anthropic.", "us.anthropic.", "global.amazon.",
                   "accounts/fireworks/models/", "fireworks_ai/"):
        if raw.startswith(prefix):
            raw = raw[len(prefix):]
    return raw


def _tok(n):
    if n >= 1_000_000:
        return f"{n / 1e6:.1f}M"
    if n >= 1000:
        return f"{n / 1e3:.0f}k"
    return str(n)


def usage_lines(transcript):
    """One or two lines for the brief: models used, rounds/calls, tokens and list-price cost. Same dedupe as
    claude-cost-by-day.py (Claude Code repeats one API call's usage on every content-block line); subagent
    (sidechain) transcripts are skipped, so a session that spawned agents is undercounted."""
    seen, models, calls, rounds = set(), set(), 0, 0
    tot = dict(inp=0, out=0, cr=0, w5=0, w1h=0)
    cost = 0.0
    priced = True
    for line in open(transcript, encoding="utf-8", errors="replace"):
        try:
            o = json.loads(line)
        except ValueError:
            continue
        if o.get("isSidechain"):
            continue
        m = o.get("message") or {}
        if o.get("type") == "user" and not o.get("isMeta"):
            c = m.get("content")
            text = c if isinstance(c, str) else "\n".join(
                x.get("text", "") for x in c or [] if isinstance(x, dict) and x.get("type") == "text")
            if ((o.get("origin") or {}).get("kind") not in (None, "human")
                    or not text.strip() or text.lstrip().startswith("<task-notification>")):
                pass
            else:
                rounds += 1
        if o.get("type") != "assistant" or not isinstance(m, dict):
            continue
        u, model = m.get("usage"), m.get("model") or ""
        if not u or not model:
            continue
        key = (m.get("id"), o.get("requestId"))
        if key in seen:
            continue
        seen.add(key)
        calls += 1
        models.add(model)
        cc = u.get("cache_creation") or {}
        w1h = cc.get("ephemeral_1h_input_tokens", 0)
        w5 = u.get("cache_creation_input_tokens", 0) - w1h
        vals = (u.get("input_tokens", 0), u.get("output_tokens", 0),
                u.get("cache_read_input_tokens", 0), w5, w1h)
        for k, v in zip(("inp", "out", "cr", "w5", "w1h"), vals):
            tot[k] += v
        fam = _price_family(model)
        if fam:
            p = PRICES[fam]
            cost += sum(v * rate for v, rate in zip(vals, p)) / 1e6
        else:
            priced = False
    if not calls:
        return []
    names = ", ".join(sorted(_model_name(m) for m in models))
    lines = [f"usage    {names} · {rounds} round{'' if rounds == 1 else 's'} · {calls} call{'' if calls == 1 else 's'}"]
    toks = f"tokens   in {_tok(tot['inp'])} · out {_tok(tot['out'])} · cache read {_tok(tot['cr'])}"
    if tot["w5"] or tot["w1h"]:
        toks += f" · cache write {_tok(tot['w5'] + tot['w1h'])}"
    toks += f" · ${cost:.2f} list" if priced else " · $ n/a (no price table)"
    lines.append(toks)
    return lines


def recap_lines(transcript, full=True):
    """The mechanical recap. full=False keeps only `did` and `changed` (the model summary covers the rest)."""
    try:
        prompts, commits, files, last_reply = recap(transcript)
    except Exception:
        return []
    lines = []
    if prompts and full:
        lines.append(f"asked ({len(prompts)})")
        shown = prompts if len(prompts) <= 6 else prompts[:2] + [f"… {len(prompts) - 5} more"] + prompts[-3:]
        lines += [f"  · {p[:WIDTH - 6]}" + ("…" if len(p) > WIDTH - 6 else "") for p in shown]
    if commits:
        lines.append(f"did ({len(commits)} commits)")
        many = len({r for r, _s, _t in commits}) > 1
        lines += [f"  · {(r.name + ' ') if many else ''}{sha} {subj[:WIDTH - 20]}" for r, sha, subj in commits[-8:]]
    if files:
        lines.append("changed")
        for repo, names in files.items():
            lines += _wrap(repo, ", ".join(names[:8]) + (f" +{len(names) - 8}" if len(names) > 8 else ""))
    if last_reply and full:
        import textwrap
        body = [l for l in last_reply.strip().splitlines() if l.strip()][:4]
        lines.append("last reply")
        for l in body:
            lines += ["  " + w for w in textwrap.wrap(l.strip(), WIDTH - 2)[:2]]
    return lines


def dialogue(transcript, budget=24000):
    """The conversation as plain 'YJ:' / 'Claude:' turns (tool calls left out, each turn capped), newest kept
    when it is too long: the input for the model summary."""
    turns = []
    for line in open(transcript, encoding="utf-8", errors="replace"):
        try:
            o = json.loads(line)
        except ValueError:
            continue
        if o.get("isSidechain") or o.get("isMeta"):
            continue
        content = (o.get("message") or {}).get("content")
        texts = [content] if isinstance(content, str) else [
            c.get("text", "") for c in content or [] if isinstance(c, dict) and c.get("type") == "text"]
        text = "\n".join(t for t in texts if t.strip())
        if not text.strip() or text.strip() == ".":
            continue
        if o.get("type") == "user":
            if (o.get("origin") or {}).get("kind") not in (None, "human"):
                continue
            m = re.search(r"<command-name>(/[\w:-]+)</command-name>", text)
            if m:
                text = m.group(1) + " " + (re.search(r"<command-args>(.*?)</command-args>", text, re.S) or [None, ""])[1]
            elif text.lstrip().startswith("<"):
                continue
            turns.append("YJ: " + text.strip()[:1500])
        elif o.get("type") == "assistant":
            turns.append("Claude: " + text.strip()[:2500])
    out, size = [], 0
    for t in reversed(turns):
        if size + len(t) > budget:
            out.append("[earlier turns left out]")
            break
        out.append(t)
        size += len(t)
    return "\n\n".join(reversed(out))


SUMMARY_PROMPT = """You write the recap YJ reads in the terminal right after a Claude Code session ended.
Below: the conversation (tool calls left out), the commits it made, and the State of the cases it touched.

Write 4 to 10 short lines of plain text (no markdown headings, no bold, no tables), each at most 96
characters, in English. Cover, in this order: what YJ wanted; what was done or decided (concrete:
names of scripts, behaviours, numbers); what is left open or what YJ has to do next. Use "- " bullets.
Only state what the material below says; if the session ended mid-task, say so. No preamble.
"""


def compose(job, summary):
    """The brief: header, usage, then the model summary (or the full mechanical recap), cases, footer."""
    lines = [job["header"]]
    if job.get("usage"):
        lines += [""] + job["usage"]
    if summary:
        import textwrap
        lines.append("")
        for l in summary.strip().splitlines():
            bullet = l.startswith("- ")
            lines += textwrap.wrap(l.rstrip(), WIDTH, subsequent_indent="  " if bullet else "") or [""]
        if job["did"]:
            lines += [""] + job["did"]
    elif job["recap"]:
        lines += [""] + job["recap"]
    lines += job["cases"] + [""] + job["footer"]
    return "\n".join(lines) + "\n"


def brief_dir():
    return Path(os.environ.get("XDG_RUNTIME_DIR") or "/tmp") / "cc-brief"


def summarize(job_path):
    """Background: ask the model for the summary, rewrite the brief with it, drop the pending marker.
    Any failure leaves the mechanical brief in place."""
    job = json.loads(Path(job_path).read_text())
    out = brief_dir() / job["tty"]
    pending = out.with_suffix(".pending")
    try:
        material = (SUMMARY_PROMPT + "\n=== conversation ===\n" + job["dialogue"]
                    + "\n\n=== commits and files ===\n" + "\n".join(job["did"] or ["(none)"])
                    + "\n\n=== cases touched (State) ===\n" + ("\n".join(job["cases"]) or "(none)"))
        env = {k: v for k, v in os.environ.items()
               if k not in ("CLAUDECODE", "CLAUDE_CODE_SESSION_ID", "CLAUDE_CODE_CHILD_SESSION", "CLAUDE_PID")}
        res = subprocess.run(["claude", "-p", "--bare", "--no-session-persistence", "--tools", "",
                              "--model", os.environ.get("CC_BRIEF_MODEL", "sonnet")],
                             input=material, capture_output=True, text=True, timeout=120, cwd="/tmp", env=env)
        summary = res.stdout.strip() if res.returncode == 0 else ""
        if summary:
            tmp = out.with_suffix(".tmp")
            tmp.write_text(compose(job, summary))
            tmp.replace(out)
    finally:
        pending.unlink(missing_ok=True)
        Path(job_path).unlink(missing_ok=True)


def write_brief(hook, touched, sha):
    """Write the mechanical brief now (the fallback), then start the model summary in the background; the
    shell (fish: cc-brief.fish in ~/.flakes) waits for it while `<tty>.pending` exists."""
    if hook.get("reason") == "clear":
        return                      # the TUI stays up after /clear; the shell would show it much later
    tty = session_tty()
    if not tty:
        return
    transcript = hook.get("transcript_path") or ""
    _t, first, last = scan(transcript) if transcript else ({}, None, None)
    span = ""
    try:
        a, b = (datetime.fromisoformat(x.replace("Z", "+00:00")) for x in (first, last))
        mins = int((b - a).total_seconds() // 60)
        span = f" · {mins // 60}h{mins % 60:02d}m" if mins >= 60 else f" · {mins}m"
    except Exception:
        pass
    title = _session_title(transcript)
    top = f"── session ended · {ROOT.name} · {datetime.now(CST).strftime('%H:%M')} CST{span}" + (f" · {title}" if title else "") + " "
    stale = set()
    try:
        if not HAS_BEANS:
            raise RuntimeError("no beans")
        import importlib.util
        nudge_path = ROOT / ".claude" / "scripts" / "case-nudge.py"
        if not nudge_path.exists():
            nudge_path = Path.home() / ".claude" / "scripts" / "case-nudge.py"
        spec = importlib.util.spec_from_file_location("case_nudge", nudge_path)
        nudge = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(nudge)
        quiet, _a, _b = scan(transcript, commits=False)
        stale = {b for b, ts in quiet.items() if nudge._stale(b, ts)}
    except Exception:
        pass
    checks = _checks_due() if touched else {}
    cases = []
    for bid in sorted(touched, key=lambda b: touched[b], reverse=True)[:5]:
        cases += [""] + case_block(bid, bid in stale, checks)
    if HAS_BEANS and not touched:
        cases += ["", "no case touched: nothing to settle"]
    elif len(touched) > 5:
        cases += ["", f"+{len(touched) - 5} more: " + " ".join(sorted(touched)[5:])]
    footer = []
    if sha:
        footer.append(f"saved    beans committed {sha} · push running in the background")
    elif touched:
        footer.append("saved    nothing new to commit (bean files already committed)")
    if hook.get("session_id"):
        footer.append(f"resume   claude -r {hook['session_id']}")
    if touched:
        footer.append(f"pick up  /pickup {sorted(touched, key=lambda b: touched[b])[-1]} (or name it in a prompt)")
    job = {"tty": tty, "header": top + "─" * max(4, WIDTH - len(top)),
           "usage": usage_lines(transcript) if transcript else [],
           "recap": recap_lines(transcript) if transcript else [],
           "did": recap_lines(transcript, full=False) if transcript else [],
           "cases": cases, "footer": footer}
    out = brief_dir() / tty
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(compose(job, None))
    if not transcript or os.environ.get("CC_BRIEF_MODEL") == "off":
        return
    job["dialogue"] = dialogue(transcript)
    job_path = out.with_suffix(".job.json")
    job_path.write_text(json.dumps(job))
    out.with_suffix(".pending").write_text(str(os.getpid()))
    subprocess.Popen([sys.executable, str(Path(__file__).resolve()), "--summarize", str(job_path)],
                     start_new_session=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                     stderr=subprocess.DEVNULL, cwd="/tmp")


def git(*args, timeout=10):
    return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, timeout=timeout)


def commit_beans(ids):
    """Commit the touched bean files that are still dirty, nothing else, then push in the background.
    Path-limited (`git commit -- <paths>` builds the commit from HEAD plus those paths), so whatever else
    sits in the shared index is never swept in. A held lock or a git error skips silently."""
    try:
        lock = open(Path(os.environ.get("XDG_RUNTIME_DIR") or "/tmp") / "session-touched.lock", "w")
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return None
    try:
        paths = []
        bdir = beans_dir()
        for line in git("status", "--porcelain", "--", bdir).stdout.splitlines():
            rel = line[3:].split(" -> ")[-1].strip().strip('"')
            if rel.startswith(bdir + "/") and rel.endswith(".md") and rel.split("/")[-1].split("--")[0] in ids:
                paths.append(rel)
        if not paths:
            return None
        names = " ".join(sorted({p.split("/")[-1].split("--")[0] for p in paths}))
        git("add", "--", *paths)
        msg = f"beans: {names} (session end)\n\nCo-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
        if git("commit", "-q", "-m", msg, "--", *paths).returncode == 0:
            subprocess.Popen(["timeout", "60", "git", "push", "-q"], cwd=ROOT, start_new_session=True,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            return git("rev-parse", "--short", "HEAD").stdout.strip()
    except Exception:
        pass
    return None


if __name__ == "__main__":
    sys.exit(main())
