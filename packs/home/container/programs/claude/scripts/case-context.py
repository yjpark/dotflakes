#!/usr/bin/env python3
"""UserPromptSubmit hook: when a prompt names a bean, inject that bean's `## State` block.

This is the "attach" step of case memory (the `case` skill; design and trial in the notes
vault, _WIP/Docs/case-memory-in-notes.md): typing "continue yj-kxhy" is enough for a fresh
session to know where the case stands, without resuming the old session or reading the
whole bean.

Runs in every repo. The beans root is the nearest directory at or above the session's cwd
that holds a `.beans.yml`; its `path` and `prefix` decide where the bean files live and
what a bean id looks like. No `.beans.yml` -> nothing happens.

For each bean id in the prompt (at most 3, first mention per session only), emit the
bean's title and status, its `## State` section, and its open checks. A bean with no
State block gets a one-line instruction to write one first. Checks are read only when
the root has `.claude/scripts/checks.py` (the notes vault's deferred-check log).

Lookup mode, for a case the agent identified itself (the hook only sees ids the user typed):

    python3 ~/.claude/scripts/case-context.py --bean yj-kxhy [yj-xxxx ...]

prints the same block to stdout, with no per-session dedupe; the root is found from cwd.

Reads the bean files directly (no `beans` subprocess) so it stays fast on every prompt.
Always exits 0 in hook mode: it must never block a prompt.
"""

import importlib.util
import json
import os
import re
import sys
from pathlib import Path

MAX_BEANS = 3


def find_root(start):
    p = Path(start).resolve()
    for d in (p, *p.parents):
        if (d / ".beans.yml").is_file():
            return d
    return None


def beans_config(root):
    text = (root / ".beans.yml").read_text(errors="ignore")

    def get(key, default):
        m = re.search(rf"^\s*{key}:\s*['\"]?([^'\"\s#]+)", text, re.M)
        return m.group(1) if m else default

    path = get("path", ".beans")
    prefix = get("prefix", "")
    try:
        n = int(get("id_length", "4"))
    except ValueError:
        n = 4
    if not prefix:
        return None
    return root / path, re.compile(rf"\b{re.escape(prefix)}[a-z0-9]{{{n}}}\b")


def seen_path(session_id):
    base = Path(os.environ.get("XDG_RUNTIME_DIR") or f"/tmp/claude-{os.getuid()}") / "case-context"
    base.mkdir(parents=True, exist_ok=True)
    return base / f"{re.sub(r'[^A-Za-z0-9-]', '', session_id) or 'nosession'}.json"


def bean_file(bean_dir, bid):
    hits = sorted(bean_dir.glob(f"**/{bid}--*.md"))
    return hits[0] if hits else None


def front(text, key):
    m = re.search(rf"^{key}:\s*'?(.*?)'?\s*$", text.split("\n---", 2)[0], re.M)
    return m.group(1) if m else "?"


def state_block(text):
    m = re.search(r"^## State\n(.*?)(?=^## |\Z)", text, re.M | re.S)
    return m.group(1).strip() if m else None


def handover_block(text):
    """The `## Handover` section (the resume block), or None. State is the overview; this is
    where the last session stopped (skill `case`, split of 10 Dec 2026)."""
    m = re.search(r"^## Handover\n(.*?)(?=^## |\Z)", text, re.M | re.S)
    return m.group(1).strip() if m else None


def open_checks(root, bid):
    # The checks module must come from the discovered root, not from this script's
    # directory: the script lives in ~/.claude/scripts, the check log in the repo.
    mod_path = root / ".claude" / "scripts" / "checks.py"
    if not mod_path.is_file():
        return []
    try:
        spec = importlib.util.spec_from_file_location("case_context_checks", mod_path)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        return [c for c in mod.fold().values() if c.get("state") == "open" and c.get("bean") == bid]
    except Exception:
        return []


def render(root, bean_dir, bid, path):
    text = path.read_text(errors="ignore")
    out = [f"### {bid} · {front(text, 'status')} · {front(text, 'title')}"]
    st = state_block(text)
    if st:
        out.append(st)
    else:
        out.append(
            "(no `## State` block: before working on this case, write one at the top of the body, "
            "from its log, per the `case` skill)"
        )
    ho = handover_block(text)
    if ho:
        out.append("## Handover\n" + ho)
    for c in open_checks(root, bid):
        out.append(f"open check: {c['id']} due {c.get('due')} · {c.get('what', '')}")
    out.append(f"file: {path.relative_to(root)}")
    return "\n".join(out)


def lookup(ids):
    root = find_root(os.getcwd())
    cfg = root and beans_config(root)
    if not cfg:
        sys.exit("case-context: no .beans.yml (with a prefix) at or above the current directory")
    bean_dir, _ = cfg
    for bid in ids:
        path = bean_file(bean_dir, bid)
        print(render(root, bean_dir, bid, path) if path else f"### {bid}: no such bean")
        print()


def main():
    if len(sys.argv) > 1 and sys.argv[1] == "--bean":
        lookup(sys.argv[2:] or sys.exit("usage: case-context.py --bean <id> [...]"))
        return
    try:
        data = json.load(sys.stdin)
    except Exception:
        return
    prompt = data.get("prompt") or ""
    root = find_root(data.get("cwd") or os.environ.get("CLAUDE_PROJECT_DIR") or os.getcwd())
    cfg = root and beans_config(root)
    if not cfg:
        return
    bean_dir, bean_id = cfg
    ids = list(dict.fromkeys(bean_id.findall(prompt)))
    if not ids:
        return
    sp = seen_path(data.get("session_id") or "")
    try:
        seen = set(json.loads(sp.read_text()))
    except Exception:
        seen = set()
    blocks = []
    for bid in ids:
        if bid in seen or len(blocks) >= MAX_BEANS:
            continue
        path = bean_file(bean_dir, bid)
        if not path:
            continue
        blocks.append(render(root, bean_dir, bid, path))
        seen.add(bid)
    if not blocks:
        return
    try:
        sp.write_text(json.dumps(sorted(seen)))
    except Exception:
        pass
    ctx = (
        "Case memory (injected once per session per bean; protocol in the `case` skill). "
        "Start from this State and Handover; open read-next or the log only when the task needs it. "
        "Before switching away: replace its Handover, and rewrite State only if the case itself changed.\n\n"
        + "\n\n".join(blocks)
    )
    print(json.dumps({"hookSpecificOutput": {"hookEventName": "UserPromptSubmit", "additionalContext": ctx}}))


if __name__ == "__main__":
    if "--bean" in sys.argv[1:2]:
        main()  # lookup mode: let errors show
    else:
        try:
            main()
        except Exception:
            pass
        sys.exit(0)
