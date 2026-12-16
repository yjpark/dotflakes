{ pkgs, ... }:
let
  # Claude Code status line wrapper: runs ccline on the statusLine JSON from
  # stdin, then appends `kudo-shim puppet line` when driving puppets (empty or
  # absent kudo-shim leaves ccline's output untouched).
  claudeStatusline = pkgs.writeShellScriptBin "claude-statusline" ''
    input=$(cat)
    main=$(printf '%s' "$input" | ccline 2>/dev/null) || main=""
    puppet=$(kudo-shim puppet line 2>/dev/null) || puppet=""
    if [ -n "$puppet" ] && [ -n "$main" ]; then
      printf '%s │ %s\n' "$main" "$puppet"
    elif [ -n "$puppet" ]; then
      printf '%s\n' "$puppet"
    elif [ -n "$main" ]; then
      printf '%s\n' "$main"
    fi
  '';
in
{
  home.packages = [ claudeStatusline ];

  home.file.".claude/justfile" = {
    source = ./claude.justfile;
  };
  home.file.".claude/settings.json" = {
    source = ./settings.json;
  };
  home.file.".claude/ccline/config.toml" = {
    source = ./ccline.config.toml;
  };

  # Codex asks to trust a new hook on first run (/hooks).
  home.file.".codex/hooks.json".source = (pkgs.formats.json { }).generate "codex-hooks.json" {
    # kudo puppet-mode wake and progress (yolo only; no-op where kudo-codex-wake / kudo-shim are absent).
    hooks = {
      Stop = [{
        hooks = [{
          type = "command";
          command = "command -v kudo-codex-wake >/dev/null 2>&1 && exec kudo-codex-wake; exit 0";
          timeout = 86400;
        }];
      }];
      UserPromptSubmit = [{
        hooks = [{
          type = "command";
          command = "command -v kudo-shim >/dev/null 2>&1 && exec kudo-shim puppet notify user-prompt-submit; exit 0";
          timeout = 10;
        }];
      }];
      PostToolUse = [{
        hooks = [{
          type = "command";
          command = "command -v kudo-shim >/dev/null 2>&1 && exec kudo-shim puppet notify post-tool-use; exit 0";
          timeout = 10;
        }];
      }];
    };
  };
}
