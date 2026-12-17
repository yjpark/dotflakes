#!/usr/bin/env bash
set -euo pipefail

# Codex CLI against DeepSeek (OpenAI-compatible Responses API).
#
# Authentication goes through OneCLI: the placeholder DEEPSEEK_API_KEY below is
# replaced with the real key on api.deepseek.com by the OneCLI proxy, which is
# also why the container-wide NO_PROXY leaves api.deepseek.com unset. The
# provider itself is declared by the Nix-managed `deepseek` profile
# (~/.codex/deepseek.config.toml), layered over the user's config.toml.
#
# Login shells get the proxy from /etc/profile.d/onecli-proxy.sh; source it
# here too so non-login shells still have the authenticated proxy.
if [[ -z "${HTTPS_PROXY:-}" && -r /etc/onecli-proxy-auth ]]; then
  # shellcheck disable=SC1091
  . /etc/onecli-proxy-auth
  export HTTPS_PROXY HTTP_PROXY
fi

unset OPENAI_API_KEY OPENAI_BASE_URL

export DEEPSEEK_API_KEY="onecli-managed"

# `codex app-server` does not accept --profile; route it through the wrapper
# that applies the deepseek settings as -c overrides instead.
if [[ "${1:-}" == "app-server" ]]; then
  shift
  exec codex-deepseek-app-server "$@"
fi

exec codex --profile deepseek "$@"
