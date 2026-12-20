#!/usr/bin/env bash
set -euo pipefail

# Codex CLI against Bailian Token Plan via Bifrost OpenAI passthrough
# (Responses API). The provider is declared by the Nix-managed `bailian`
# profile (~/.codex/bailian.config.toml), layered over the user's config.toml.
if [[ -z "${BIFROST_LLM_VK:-}" && -r "$HOME/.config/bifrost/llm-vk.env" ]]; then
  set -a
  # shellcheck source=/dev/null
  . "$HOME/.config/bifrost/llm-vk.env"
  set +a
fi

if [[ -z "${BIFROST_LLM_VK:-}" ]]; then
  printf 'codex-bailian: missing BIFROST_LLM_VK (and ~/.config/bifrost/llm-vk.env not readable)\n' >&2
  exit 1
fi

unset OPENAI_API_KEY OPENAI_BASE_URL

# `codex app-server` does not accept --profile; route it through the wrapper
# that applies the bailian settings as -c overrides instead.
if [[ "${1:-}" == "app-server" ]]; then
  shift
  exec codex-bailian-app-server "$@"
fi

exec codex --profile bailian "$@"
