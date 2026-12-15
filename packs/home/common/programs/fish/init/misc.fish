set -x EDITOR nvim

set -x fish_greeting ""

set -x FLOX_SHELL fish
set -x FLOX_PROMPT_DISABLE 1

# sccache is OPT-IN (was default-on). For single-checkout incremental dev it's
# near-useless — observed ~0.8% hit rate — while costing ~1GB of cache on a
# disk-tight box and fighting cargo's own incremental compilation. Enable it where
# it pays off (CI / frequent clean builds / many worktrees) with:
#     set -Ux USE_SCCACHE 1
if set -q USE_SCCACHE
    set -x RUSTC_WRAPPER sccache
end

if command -q shadowenv
    shadowenv init fish | source
end

# television fish integration is using the shared version instead of the version after custimization
#source /nix/store/0vxxc4ifpdk28hiakxagnnfzs2hihkki-television-0.15.0/share/television/completion.fish
source ~/.config/fish/completions/television-completion.fish

