#!/usr/bin/env bash
set -euo pipefail

export ANTHROPIC_BASE_URL="https://api.deepseek.com/anthropic"
export ANTHROPIC_AUTH_TOKEN="onecli-managed"
export ANTHROPIC_MODEL="opusplan"
# The [1m] suffix declares the 1M context (DeepSeek: 1M context, 384K max output).
# Without it Claude Code only assumes 1M and warns that the model is unrecognized.
# The small/fast (haiku) class stays plain, as in DeepSeek's own Claude Code setup.
export ANTHROPIC_DEFAULT_OPUS_MODEL="deepseek-v4-pro[1m]"
export ANTHROPIC_DEFAULT_FABLE_MODEL="deepseek-v4-pro[1m]"
export ANTHROPIC_DEFAULT_SONNET_MODEL="deepseek-flash[1m]"
export ANTHROPIC_DEFAULT_HAIKU_MODEL="deepseek-flash"
# DeepSeek's recommended auto-compact window (75% of 1M). It also resolves the
# auto-compact source to "env", which suppresses the unknown-model notice.
export CLAUDE_CODE_AUTO_COMPACT_WINDOW=786432

exec claude "$@"
