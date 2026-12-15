---
name: kudo-puppet-enter
description: Put this Codex session in puppet mode so a controller session elsewhere in the kudo mesh can drive it. Shows a six-digit code, relies on the always-installed Stop hook as the mail wake, and from then on runs each authenticated `PUPPET #n` prompt as if YJ typed it, replying with the answer. Use on "/kudo-puppet-enter" or "let another session drive this one".
---

# kudo-puppet-enter (Codex variant)

This is the Codex edition. The protocol (HELLO / `#n` prompts / QUIT, codes,
replies, wrong-code handling) is exactly the one in `upstream.md` next to this
file, written for Claude Code and agy. **Read `upstream.md` fully, then follow
it, with these Codex differences only:**

1. **Harness is `codex`.** `/kudo-session-list` shows it as `unknown`; that is
   expected, do not ask YJ. No `--session` is needed: `kudo-shim` resolves this
   session by itself from the shell and from the hook.
2. **Never run `kudo-shim puppet hook`** and never arm an agy-style background
   waiter. The wake is already installed globally: a Codex Stop hook
   (`kudo-codex-wake`, in `~/.codex/hooks.json`) blocks on `kudo-shim
   wait-message`; when mail arrives it returns it as the next prompt, so the
   turn continues and the mail shows up as the hook's reason text. It does
   nothing while puppet mode is off. Treat that hook text exactly like the
   "system reminder" mail in the upstream steps.
3. **Hook trust.** Codex stores trust per hook and per profile. If the Stop
   hook has not been trusted yet, mail will not wake this session: check
   `kudo-shim puppet status` still shows `role=target`, and tell YJ once to
   open `/hooks` and trust the `stop` entry for this profile (or relaunch with
   `--dangerously-bypass-hook-trust` for a one-off). Do not edit `config.toml`
   to trust it yourself.
4. **Ending a turn is how the wake arms.** After `puppet on. id: <id>  code:
   <code>`, end the turn; the Stop hook then waits for mail (the TUI shows the
   turn as running, Esc interrupts it). After every handled PUPPET prompt just
   end the turn again; nothing to re-arm.
5. **Leaving:** `/kudo-puppet-exit` works unchanged (its hook-removal note does
   not apply: the Codex hook is shared and inert without state).
