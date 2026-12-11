#!/usr/bin/env python3
"""ctx-guard: keep a big session from going cold the expensive way (measured 24 Nov 2026).

A session with a large context is cheap while its prompt cache is warm (cache read, ~0.05x) and
expensive when it goes cold (a full rewrite, ~1.25x). So once the context passes WARN tokens:

  prompt     (UserPromptSubmit, sync)        tell the user: wrap up with /handoff, then /clear.
  stop       (Stop, async + asyncRewake)     after each turn, wait while the user is idle:
                                              every PING s  wake the model with a keep-warm ping,
                                              at IDLE s     wake it with the AUTO WRAP-UP order,
                                              then stop (the cache may go cold afterwards, State is saved).
  statusline (called by the status line)     a coloured segment: yellow at WARN, red at HARD or after
                                              the auto wrap-up.

A wake is exit code 2 from an asyncRewake hook: stderr reaches the model as a system reminder even
when the session is idle. Every new turn starts a new watcher (a generation counter), so a watcher
that finds a newer one exits 0 without waking anyone. Never blocks, never fails: all errors exit 0.

Every repo since 30 Nov 2026 (beans flakes-529a, flakes-yb4q). Single source: personal/claude/, installed
from here by the parent flake and the personal container alike. The AUTO WRAP-UP runs
the `handoff` skill, which saves State into the repo's tracker, so it only fires when one sits at or
above the session cwd: a `.beans.yml`, or a `.kinora/config.styx` declaring a case root (`tasks` or
`plans`, see the `case` skill) with `kinora` on PATH. Anywhere else a big session
gets the warning and the pings, then goes quiet.

State: $XDG_RUNTIME_DIR/ctx-guard/<session_id>.json (a /clear is a new session id, so it resets).
Knobs (env): CTX_GUARD=0 off, CTX_GUARD_WARN_TOKENS (200000), CTX_GUARD_HARD_TOKENS (350000),
CTX_GUARD_PING_SEC (240, must stay under the 5 min cache TTL), CTX_GUARD_IDLE_SEC (900),
CTX_GUARD_PING_TOKENS (50000: from here pings start, below WARN without warning or wrap-up),
CTX_GUARD_PING_MAX_IDLE_SEC (1800: below WARN, stop pinging after this much user idle time).
Every ping is a visible turn, so the window is deliberately short: past ~30 min away the chance of a
return is low and the pings are pure transcript noise. Set it to 0 (or PING_TOKENS above WARN) to
turn them off entirely.

Keep mode (bean flakes-4bmi, 7 Dec 2026), for work that needs a big context: the `/ctx-keep` skill turns it
on for this session, `/ctx-auto` back off (the prompt hook catches the command, and the skill runs
`ctx-guard.py set keep|auto` with $CLAUDE_CODE_SESSION_ID), or launch with CTX_GUARD_KEEP=1.
While on: no warnings, no auto wrap-up, no "prefer /clear" nag; pings run for CTX_GUARD_KEEP_IDLE_SEC
(3600) of idle time, and a tracked session at >= WARN gets ONE quiet checkpoint per idle episode at IDLE
s (State of the touched cases rewritten, no stage note, nothing marked wrapped). Then the cache goes cold.

Sparse mode, for sessions used in short bursts with long idle gaps where a keep-warm ping is pure noise:
the `/ctx-sparse` skill turns it on (same prompt-hook + `ctx-guard.py set` mechanism), `/ctx-auto` back off,
or launch with CTX_GUARD_SPARSE=1. While on: no keep-warm pings at all, no warnings, no auto wrap-up; the
cache goes cold between uses, and the statusline carries a quiet `💤 ctx Nk · sparse` segment (coloured
at WARN/HARD) instead of waking the model.
"""

import json
import os
import re
import shutil
import sys
import time
from pathlib import Path


def _int(name, default):
    try:
        return int(os.environ.get(name, default))
    except ValueError:
        return default


WARN = _int("CTX_GUARD_WARN_TOKENS", 200_000)
HARD = _int("CTX_GUARD_HARD_TOKENS", 350_000)
PING = _int("CTX_GUARD_PING_SEC", 240)
IDLE = _int("CTX_GUARD_IDLE_SEC", 900)
# Below WARN a session gets keep-warm pings only (no warning, no wrap-up): a ping is a cache read
# (~0.05x input), a cold return is a rewrite (~1.25x), so ~25 pings (~100 min) break even.
PING_TOKENS = _int("CTX_GUARD_PING_TOKENS", 50_000)
PING_MAX_IDLE = _int("CTX_GUARD_PING_MAX_IDLE_SEC", 1800)
KEEP_IDLE = _int("CTX_GUARD_KEEP_IDLE_SEC", 3600)
KEEP_DEFAULT = os.environ.get("CTX_GUARD_KEEP") == "1"
SPARSE_DEFAULT = os.environ.get("CTX_GUARD_SPARSE") == "1"
# The /ctx-keep, /ctx-sparse and /ctx-auto skills. The prompt hook catches the command itself (raw
# `/ctx-sparse` or the expanded `<command-name>/ctx-sparse`), so the switch holds before the skill's own
# turn; the skill then runs `ctx-guard.py set keep|sparse|auto` as the belt-and-braces path.
MODE_MARK = re.compile(r"(?:^|<command-name>)\s*/ctx-(keep|sparse|auto)\b")
REARM_GROWTH = 30_000  # after a wrap-up, arm again only once the context grew this much
TAG = "[ctx-guard]"


def state_path(sid):
    root = Path(os.environ.get("XDG_RUNTIME_DIR") or f"/tmp/claude-{os.getuid()}") / "ctx-guard"
    root.mkdir(parents=True, exist_ok=True)
    return root / (re.sub(r"[^A-Za-z0-9-]", "", sid or "") or "nosession")


def load(sid):
    try:
        return json.loads(state_path(sid).with_suffix(".json").read_text())
    except Exception:
        return {}


def save(sid, st):
    p = state_path(sid).with_suffix(".json")
    tmp = p.with_suffix(".tmp")
    tmp.write_text(json.dumps(st))
    os.replace(tmp, p)


def ctx_tokens(transcript):
    """Context size of the last main-chain assistant turn: input + cache read + cache write."""
    try:
        size = os.path.getsize(transcript)
        with open(transcript, "rb") as f:
            f.seek(max(0, size - 4_000_000))
            lines = f.read().decode("utf-8", "ignore").splitlines()
    except Exception:
        return 0
    for line in reversed(lines):
        if '"usage"' not in line:
            continue
        try:
            d = json.loads(line)
        except Exception:
            continue
        if d.get("isSidechain"):
            continue
        u = (d.get("message") or {}).get("usage")
        if u:
            return (u.get("input_tokens", 0) + u.get("cache_read_input_tokens", 0)
                    + u.get("cache_creation_input_tokens", 0))
    return 0


CASE_ROOT = re.compile(r"^\s*(tasks|plans)\s*\{", re.M)


def has_tracker(cwd):
    """True when the nearest tracker at or above cwd can hold State, so `handoff` can save it: a
    `.beans.yml`, or a kinora store with a case root (`tasks`/`plans`) and `kinora` on PATH."""
    try:
        p = Path(cwd or os.getcwd()).resolve()
    except Exception:
        return False
    for d in (p, *p.parents):
        if (d / ".beans.yml").is_file():
            return True
        cfg = d / ".kinora" / "config.styx"
        if cfg.is_file():
            try:
                return bool(CASE_ROOT.search(cfg.read_text())) and shutil.which("kinora") is not None
            except Exception:
                return False
    return False


def kfmt(n):
    return f"{round(n / 1000)}k"


def out_json(obj):
    sys.stdout.write(json.dumps(obj))


def is_own_wake(prompt):
    """Our asyncRewake arrives as a prompt. It used to start with TAG; since ~Nov 2026 Claude Code wraps
    it as `<task-notification>…Stop hook blocking error…[ctx-guard] …`, so a startswith check missed it,
    every ping reset last_user_ts, and the pings read "idle 4 of 30 min" forever (bean flakes-d65a)."""
    p = prompt.lstrip()
    return p.startswith(TAG) or (TAG in p and ("<task-notification>" in p or "Stop hook" in p))


def is_keep(st):
    return st.get("keep", KEEP_DEFAULT)


def is_sparse(st):
    return st.get("sparse", SPARSE_DEFAULT)


def mode_prompt(data):
    prompt = data.get("prompt") or ""
    if is_own_wake(prompt):  # our own wake is not the user coming back
        return
    sid = data.get("session_id")
    st = load(sid)
    marks = MODE_MARK.findall(prompt)
    toggled = None
    if marks:
        toggled = marks[-1].lower()
        st["keep"] = toggled == "keep"
        st["sparse"] = toggled == "sparse"
        if toggled in ("keep", "sparse"):
            st["wrapped"] = False  # a wrapped session switched to a quiet mode pings again
    st["last_user_ts"] = time.time()
    # The user is back: retire the watcher the previous Stop started, or it wakes the model ~PING s
    # later in the middle of this turn (seen 30 Nov: pings landed mid-task and cut it short).
    st["gen"] = st.get("gen", 0) + 1
    st["pings"] = 0
    st.pop("ping_ts", None)
    ctx = ctx_tokens(data.get("transcript_path") or "") or st.get("ctx", 0)
    st["ctx"] = ctx
    st["tracker"] = tracked = has_tracker(data.get("cwd"))
    level = 2 if ctx >= HARD else 1 if ctx >= WARN else 0
    msg = None
    if toggled is not None:
        if toggled == "keep":
            msg = (f"ctx-guard: keep mode ON ({kfmt(ctx)}). No warnings or auto wrap-up; idle keep-warm for "
                   f"{KEEP_IDLE // 60} min with one quiet State checkpoint at {IDLE // 60} min. /ctx-auto turns it off.")
        elif toggled == "sparse":
            msg = (f"ctx-guard: sparse mode ON ({kfmt(ctx)}). No keep-warm pings, warnings or auto wrap-up; "
                   "the cache goes cold between uses. /ctx-auto turns it off.")
        else:
            msg = f"ctx-guard: keep/sparse mode OFF ({kfmt(ctx)}). Back to warnings and the auto wrap-up."
        st["warned"] = level if toggled == "auto" else st.get("warned", 0)
    elif is_keep(st) or is_sparse(st):
        pass
    elif level > st.get("warned", 0):
        st["warned"] = level
        if not tracked:
            msg = (f"ctx-guard: context is {kfmt(ctx)} tokens (>= {kfmt(HARD if level == 2 else WARN)}). "
                   "Every turn re-reads all of it. Write down what the next session needs, then /clear. "
                   f"No beans or kinora case root here, so there is no auto wrap-up: if you go idle I keep the cache warm for "
                   f"{IDLE // 60} min and then let it go cold.")
        elif level == 2:
            msg = (f"ctx-guard: context is {kfmt(ctx)} tokens (>= {kfmt(HARD)}). Every turn re-reads all of it. "
                   f"Run /handoff, then /clear and name the case. If you go idle {IDLE // 60} min the session "
                   "wraps itself up.")
        else:
            msg = (f"ctx-guard: context is {kfmt(ctx)} tokens (>= {kfmt(WARN)}). Finish this stage, run /handoff, "
                   f"then /clear. If you go idle, I keep the cache warm for {IDLE // 60} min and then wrap up "
                   "automatically.")
    elif st.get("wrapped") and ctx >= WARN:
        msg = (f"ctx-guard: this session was already wrapped up (State saved); context is still {kfmt(ctx)}. "
               "Prefer /clear and naming the case over continuing here.")
    save(sid, st)
    if msg:
        out_json({"systemMessage": msg})


def mode_stop(data):
    sid = data.get("session_id")
    st = load(sid)
    now = time.time()
    ctx = ctx_tokens(data.get("transcript_path") or "") or st.get("ctx", 0)
    st["ctx"] = ctx
    st["gen"] = st.get("gen", 0) + 1
    gen = st["gen"]
    if st.get("wrapped") and ctx - st.get("wrap_ctx", 0) >= REARM_GROWTH:
        st["wrapped"] = False
    st.setdefault("last_user_ts", now)
    if st.get("last_user_ts") != st.get("ping_idle0"):
        st["pings"] = 0  # a ping count belongs to one idle episode (reset by a real prompt), not the session
        st.pop("ping_ts", None)
    st["tracker"] = tracked = has_tracker(data.get("cwd"))
    save(sid, st)
    if ctx < PING_TOKENS or st.get("wrapped"):
        return 0
    if is_sparse(st):
        return 0  # sparse: no pings and no wrap-up; the cache goes cold between uses
    if is_keep(st):
        return keep_watch(sid, gen, ctx, tracked, st["last_user_ts"])
    if PING_MAX_IDLE <= 0:
        return 0
    # big: wrap up at IDLE; smaller: ping until PING_MAX_IDLE, then stop quietly. With no tracker there is
    # nothing to hand off into, so a big session pings for IDLE and then stops quietly as well.
    wrap = ctx >= WARN and tracked
    limit = IDLE if ctx >= WARN else PING_MAX_IDLE
    big = wrap
    idle0 = st["last_user_ts"]
    while True:
        wait = min(PING, idle0 + limit - time.time())
        if wait > 0:
            time.sleep(wait)
        st = load(sid)
        if st.get("gen") != gen or st.get("wrapped") or st.get("last_user_ts") != idle0:
            return 0  # a newer prompt or turn retired this watcher
        idle = time.time() - idle0
        # Backstop: however idle is measured, one episode never gets more pings than its window holds.
        if st.get("pings", 0) >= limit // max(1, PING) + 1 and not (big and idle >= IDLE):
            return 0
        if idle >= limit and not big:
            st = load(sid)
            if st.get("gen") == gen:
                st.pop("ping_ts", None)
                save(sid, st)
            return 0  # let the cache go cold; a rewrite under WARN is cheaper than pinging on
        if big and idle >= IDLE:  # only a tracked session at >= WARN wraps up; smaller ones just ping
            st["wrapped"] = True
            st["wrap_ctx"] = ctx
            save(sid, st)
            sys.stderr.write(
                f"{TAG} AUTO WRAP-UP. The user has been idle {round(idle / 60)} minutes and this session holds "
                f"~{kfmt(ctx)} tokens of context, so its cache is about to go cold. Run the `handoff` skill NOW "
                "without asking any question: rewrite the State of every case (bean or case kino) touched, append the stage note, "
                "commit and push only those files. Then reply with ONE line that starts with "
                "'🔴 HANDOFF DONE' followed by the resume prompt. Nothing else.\n")
            return 2
        st["pings"] = st.get("pings", 0) + 1
        st["ping_ts"] = time.time()
        st["ping_limit"] = limit
        st["ping_idle0"] = idle0
        save(sid, st)
        sys.stderr.write(
            f"{TAG} keep-warm ping (idle {round(idle / 60)} of {max(1, limit // 60)} min, context {kfmt(ctx)}). "
            "If your last turn stopped before the user's latest request was done, finish it now. "
            "Otherwise reply with exactly '.' and nothing else, and call no tool.\n")
        return 2


def keep_watch(sid, gen, ctx, tracked, idle0):
    """Keep mode: ping for KEEP_IDLE, one quiet checkpoint at IDLE (big + tracked), then go cold."""
    limit = KEEP_IDLE
    if limit <= 0:
        return 0
    want_ckpt = ctx >= WARN and tracked
    while True:
        st = load(sid)
        ckpt_due = want_ckpt and st.get("ckpt_idle0") != idle0
        target = idle0 + IDLE if ckpt_due and time.time() < idle0 + IDLE else idle0 + limit
        wait = min(PING, target - time.time())
        if wait > 0:
            time.sleep(wait)
        st = load(sid)
        if (st.get("gen") != gen or st.get("last_user_ts") != idle0 or not is_keep(st)):
            return 0  # a newer prompt/turn retired this watcher, or keep was switched off
        idle = time.time() - idle0
        if idle >= limit or st.get("pings", 0) >= limit // max(1, PING) + 1:
            st.pop("ping_ts", None)
            save(sid, st)
            return 0  # window over: let it go cold, State was checkpointed
        if ckpt_due and idle >= IDLE:
            st["ckpt_idle0"] = idle0
            st["ckpt_ts"] = time.time()
            save(sid, st)
            sys.stderr.write(
                f"{TAG} CHECKPOINT (keep mode). The user has been idle {round(idle / 60)} minutes in a "
                f"~{kfmt(ctx)}-token session they chose to keep. Without asking anything, rewrite the `## State` "
                "of every case (bean or case kino) this session changed whose State is older than the change, "
                "then commit and push only those files. No stage note, no handoff, no /clear advice, keep working "
                "state as is. If nothing changed, do nothing. Then reply with exactly '.'\n")
            return 2
        st["pings"] = st.get("pings", 0) + 1
        st["ping_ts"] = time.time()
        st["ping_limit"] = limit
        st["ping_idle0"] = idle0
        save(sid, st)
        sys.stderr.write(
            f"{TAG} keep-warm ping (keep mode, idle {round(idle / 60)} of {limit // 60} min, context {kfmt(ctx)}). "
            "If your last turn stopped before the user's latest request was done, finish it now. "
            "Otherwise reply with exactly '.' and nothing else, and call no tool.\n")
        return 2


def mode_statusline(data):
    st = load(data.get("session_id"))
    ctx = st.get("ctx", 0)
    if is_sparse(st):
        # Informative but silent: no pings, no warnings, no wrap-up; the colour still tracks size.
        color = "1;97;41" if ctx >= HARD else "1;30;43" if ctx >= WARN else "2;36"
        sys.stdout.write(f"\x1b[{color}m 💤 ctx {kfmt(ctx)} · sparse \x1b[0m")
        return
    if is_keep(st):
        seg = f" 🔒 ctx {kfmt(ctx)} · keep"
        idle0 = st.get("last_user_ts", 0)
        if st.get("ping_ts") and idle0 and time.time() - idle0 < st.get("ping_limit", KEEP_IDLE):
            seg += f" · warm {st.get('pings', 0)} (stops at {max(1, round(KEEP_IDLE / 60))}m)"
        sys.stdout.write(f"\x1b[1;30;46m{seg} \x1b[0m" if ctx >= WARN else f"\x1b[2;36m{seg} \x1b[0m")
        return
    if ctx < WARN:
        # Below WARN the only thing running is the keep-warm ping: show it here, where it costs no
        # turn, instead of leaving the transcript to be the only place it is visible.
        limit = st.get("ping_limit", PING_MAX_IDLE)
        idle0 = st.get("last_user_ts", 0)
        if (ctx >= PING_TOKENS and not st.get("wrapped") and st.get("ping_ts")
                and idle0 and time.time() - idle0 < limit):
            sys.stdout.write(
                f"\x1b[2;37m ⟳ ctx {kfmt(ctx)} · keep-warm {st.get('pings', 0)}"
                f" (idle, stops at {max(1, round(limit / 60))}m) \x1b[0m")
        return
    k = kfmt(ctx)
    todo = "/handoff, then /clear" if st.get("tracker", True) else "note it, then /clear"
    if st.get("wrapped"):
        seg = f"\x1b[1;97;41m 🔴 WRAPPED UP at {k} · State saved · /clear, then name the case \x1b[0m"
    elif ctx >= HARD:
        seg = f"\x1b[1;97;41m ⚠ CONTEXT {k} · {todo} \x1b[0m"
    else:
        seg = f"\x1b[1;30;43m ⚠ ctx {k} · {todo} \x1b[0m"
    sys.stdout.write(seg)


def mode_set(value):
    """`ctx-guard.py set keep|sparse|auto [session_id]`: called by the mode skills."""
    sid = (sys.argv[3] if len(sys.argv) > 3 else "") or os.environ.get("CLAUDE_CODE_SESSION_ID", "")
    if value not in ("keep", "sparse", "auto") or not sid:
        print("usage: ctx-guard.py set keep|sparse|auto [session_id]  (session id from $CLAUDE_CODE_SESSION_ID)")
        return 1
    st = load(sid)
    st["keep"] = value == "keep"
    st["sparse"] = value == "sparse"
    if value in ("keep", "sparse"):
        st["wrapped"] = False
    save(sid, st)
    ctx = st.get("ctx", 0)
    if value == "keep":
        print(f"ctx-guard: keep mode ON for this session (context {kfmt(ctx)}). No warnings or auto wrap-up; "
              f"idle keep-warm {KEEP_IDLE // 60} min, one quiet State checkpoint at {IDLE // 60} min.")
    elif value == "sparse":
        print(f"ctx-guard: sparse mode ON for this session (context {kfmt(ctx)}). No keep-warm pings, warnings "
              "or auto wrap-up; the cache goes cold between uses.")
    else:
        print(f"ctx-guard: keep/sparse mode OFF for this session (context {kfmt(ctx)}). Warnings and the auto "
              "wrap-up are back.")
    return 0


def main():
    if len(sys.argv) >= 3 and sys.argv[1] == "set":
        return mode_set(sys.argv[2])
    if os.environ.get("CTX_GUARD") == "0" or len(sys.argv) < 2:
        return 0
    try:
        data = json.load(sys.stdin)
    except Exception:
        data = {}
    fn = {"prompt": mode_prompt, "stop": mode_stop, "statusline": mode_statusline}.get(sys.argv[1])
    return (fn(data) or 0) if fn else 0


if __name__ == "__main__":
    try:
        code = main()
    except Exception:
        code = 0
    sys.exit(code)
