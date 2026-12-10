#!/usr/bin/env bash
# Claude Code status line: ccline, followed by ctx-guard's segment when it has
# something to say (keep-warm pings below the warn threshold; warn/wrapped at or
# above it). ctx-guard prints nothing while the session is small, so normally
# this is just ccline's output.
input=$(cat)
main=$(printf '%s' "$input" | ccline 2>/dev/null) || main=""
guard=$(printf '%s' "$input" | python3 "$HOME/.claude/scripts/ctx-guard.py" statusline 2>/dev/null) || guard=""
printf '%s%s\n' "$main" "$guard"
