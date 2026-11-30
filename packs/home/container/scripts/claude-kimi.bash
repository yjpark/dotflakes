#!/usr/bin/env bash
set -euo pipefail

# Claude Code against the Kimi Code subscription (Anthropic-compatible API).
#
# Authentication uses Claude Code's apiKeyHelper: kimi-auth-token prints a
# fresh access token from the kimi CLI login in ~/.kimi-code and refreshes it
# when needed. Passing the settings inline keeps the helper scoped to this
# launcher, so plain `claude` and `claude-deepseek` are unaffected.
#
# Kimi's base URL takes no /v1 suffix; the Anthropic SDK appends
# /v1/messages itself.

unset ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN ANTHROPIC_MODEL \
  ANTHROPIC_DEFAULT_OPUS_MODEL ANTHROPIC_DEFAULT_SONNET_MODEL \
  ANTHROPIC_DEFAULT_HAIKU_MODEL ANTHROPIC_DEFAULT_FABLE_MODEL

export ANTHROPIC_BASE_URL="https://api.kimi.com/coding/"
export ANTHROPIC_MODEL="opusplan"
export ANTHROPIC_DEFAULT_OPUS_MODEL="k3.1-pro"
export ANTHROPIC_DEFAULT_FABLE_MODEL="k3.1-pro"
export ANTHROPIC_DEFAULT_SONNET_MODEL="kimi-for-coding"
export ANTHROPIC_DEFAULT_HAIKU_MODEL="kimi-for-coding"

# Access tokens live 15 minutes. Claude Code caches apiKeyHelper output; four
# minutes keeps it well ahead of expiry in long sessions.
export CLAUDE_CODE_API_KEY_HELPER_TTL_MS=240000

if ! helper="$(command -v kimi-auth-token)"; then
  echo "claude-kimi: kimi-auth-token not found in PATH" >&2
  exit 1
fi

settings="$(jq -cn --arg helper "$helper" '{apiKeyHelper: $helper}')"
exec claude --settings "$settings" "$@"
