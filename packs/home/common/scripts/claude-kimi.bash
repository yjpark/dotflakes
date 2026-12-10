#!/usr/bin/env bash
set -euo pipefail

# Claude Code against the Kimi Code subscription (Anthropic-compatible API).
#
# Authentication goes through OneCLI: this launcher drops kimi.com from its own
# NO_PROXY, so its api.kimi.com traffic reaches the OneCLI proxy and the real
# KIMI_API_KEY is injected in place of the placeholder token below. The
# container-wide NO_PROXY keeps kimi.com direct, so the kimi CLI keeps its own
# OAuth login. The override is scoped to this launcher, so plain `claude` and
# `claude-deepseek` are unaffected.
#
# Kimi's base URL takes no /v1 suffix; the Anthropic SDK appends
# /v1/messages itself.

unset ANTHROPIC_API_KEY ANTHROPIC_MODEL \
  ANTHROPIC_DEFAULT_OPUS_MODEL ANTHROPIC_DEFAULT_SONNET_MODEL \
  ANTHROPIC_DEFAULT_HAIKU_MODEL ANTHROPIC_DEFAULT_FABLE_MODEL

# Login shells get this from /etc/profile.d/onecli-proxy.sh; source it here too
# so non-login shells still have the authenticated proxy. On hosts the file is
# written by onecli-push-proxy-auth (host shells don't globally source it —
# only this launcher and its siblings do, keeping OneCLI's MITM scoped to
# AI API traffic).
if [[ -z "${HTTPS_PROXY:-}" && -r /etc/onecli-proxy-auth ]]; then
  # shellcheck disable=SC1091
  . /etc/onecli-proxy-auth
  export HTTPS_PROXY HTTP_PROXY
fi

# OneCLI is a MITM proxy: Node only trusts it via NODE_EXTRA_CA_CERTS, set
# per-process here so neither the system trust store nor other tools change.
if [[ -z "${NODE_EXTRA_CA_CERTS:-}" && -r /var/lib/onecli/ca.crt ]]; then
  export NODE_EXTRA_CA_CERTS="/var/lib/onecli/ca.crt"
fi

# Keep every other OneCLI bypass (Anthropic, etc.), but route kimi.com through
# OneCLI so KIMI_API_KEY is injected. Fall back to the container-wide list
# minus kimi if the shell inherited neither NO_PROXY nor no_proxy.
_kimi_no_proxy=""
IFS=',' read -r -a _kimi_entries <<< "${NO_PROXY:-${no_proxy:-localhost,127.0.0.1,::1,anthropic.com,.anthropic.com,claude.ai,.claude.ai,claude.com,.claude.com}}"
for _entry in "${_kimi_entries[@]}"; do
  case "$_entry" in
    ""|kimi.com|.kimi.com) continue ;;
  esac
  _kimi_no_proxy="${_kimi_no_proxy:+${_kimi_no_proxy},}$_entry"
done
export NO_PROXY="$_kimi_no_proxy" no_proxy="$_kimi_no_proxy"

export ANTHROPIC_BASE_URL="https://api.kimi.com/coding/"
export ANTHROPIC_AUTH_TOKEN="onecli-managed"
export ANTHROPIC_MODEL="opusplan"
# Pro+/Allegretto+ plans get the full 1M window; the [1m] suffix declares it, so
# Claude Code no longer reports the model as unrecognized and uses 1M instead of
# assuming it. The small/fast (haiku) class stays plain.
export ANTHROPIC_DEFAULT_OPUS_MODEL="k3.1-pro[1m]"
export ANTHROPIC_DEFAULT_FABLE_MODEL="k3.1-pro[1m]"
export ANTHROPIC_DEFAULT_SONNET_MODEL="kimi-for-coding[1m]"
export ANTHROPIC_DEFAULT_HAIKU_MODEL="kimi-for-coding"
# Kimi's 1M config: both context vars must match the chosen window, or sessions
# compact too early / overflow the request cap.
export CLAUDE_CODE_MAX_CONTEXT_TOKENS=1048576
export CLAUDE_CODE_AUTO_COMPACT_WINDOW=1048576

exec claude "$@"
