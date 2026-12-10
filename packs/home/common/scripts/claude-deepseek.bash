#!/usr/bin/env bash
set -euo pipefail

# Same OneCLI wiring as claude-kimi: the AUTH_TOKEN below is a placeholder
# that OneCLI replaces with the real DEEPSEEK_API_KEY when the request passes
# through it, so this launcher must ensure the authenticated proxy is present
# (containers get it globally; hosts only inside this launcher) and that Node
# trusts the OneCLI CA (per-process, not system-wide).

if [[ -z "${HTTPS_PROXY:-}" && -r /etc/onecli-proxy-auth ]]; then
  # shellcheck disable=SC1091
  . /etc/onecli-proxy-auth
  export HTTPS_PROXY HTTP_PROXY
fi

if [[ -z "${NODE_EXTRA_CA_CERTS:-}" && -r /var/lib/onecli/ca.crt ]]; then
  export NODE_EXTRA_CA_CERTS="/var/lib/onecli/ca.crt"
fi

# OneCLI refuses hosts it holds no credential for (Anthropic), so bypass those
# like the container-wide list does; fall back to this list when the shell
# inherited no NO_PROXY (typical on hosts).
_no_proxy=""
IFS=',' read -r -a _entries <<< "${NO_PROXY:-${no_proxy:-localhost,127.0.0.1,::1,anthropic.com,.anthropic.com,claude.ai,.claude.ai,claude.com,.claude.com}}"
for _entry in "${_entries[@]}"; do
  [[ -n "$_entry" ]] && _no_proxy="${_no_proxy:+${_no_proxy},}$_entry"
done
export NO_PROXY="$_no_proxy" no_proxy="$_no_proxy"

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
