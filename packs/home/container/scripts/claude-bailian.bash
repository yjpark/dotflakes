#!/usr/bin/env bash
set -euo pipefail

if [[ -z "${BIFROST_LLM_VK:-}" && -r "$HOME/.config/bifrost/llm-vk.env" ]]; then
  set -a
  # shellcheck source=/dev/null
  . "$HOME/.config/bifrost/llm-vk.env"
  set +a
fi

if [[ -z "${BIFROST_LLM_VK:-}" ]]; then
  printf 'claude-bailian: missing BIFROST_LLM_VK (and ~/.config/bifrost/llm-vk.env not readable)\n' >&2
  exit 1
fi

export ANTHROPIC_BASE_URL="http://10.100.0.4:8080/anthropic_passthrough"
export ANTHROPIC_AUTH_TOKEN="$BIFROST_LLM_VK"
export ANTHROPIC_CUSTOM_HEADERS="x-model-provider: bailian-anthropic"
export ANTHROPIC_MODEL="opusplan"
# The [1m] suffix declares the 1M context window (both qwen4-max and
# deepseek-v4.1-flash support 1M context on Bailian Token Plan).
export ANTHROPIC_DEFAULT_OPUS_MODEL="qwen4-max[1m]"
export ANTHROPIC_DEFAULT_FABLE_MODEL="qwen4-max[1m]"
export ANTHROPIC_DEFAULT_SONNET_MODEL="deepseek-v4.1-flash[1m]"
export ANTHROPIC_DEFAULT_HAIKU_MODEL="deepseek-v4.1-flash"
# Auto-compact at 75% of 1M, matching claude-deepseek.
export CLAUDE_CODE_AUTO_COMPACT_WINDOW=786432

exec claude "$@"
