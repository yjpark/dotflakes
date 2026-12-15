{ pkgs, ... }:
{
  home.file.".claude/justfile" = {
    source = ./claude.justfile;
  };
  home.file.".claude/settings.json" = {
    source = ./settings.json;
  };
  # ccline plus ctx-guard's segment; see scripts/ctx-guard.py.
  home.file.".claude/statusline.sh" = {
    source = ./statusline.sh;
  };
  home.file.".claude/ccline/config.toml" = {
    source = ./ccline.config.toml;
  };

  # Codex asks to trust a new hook on first run (/hooks).
  home.file.".codex/hooks.json".source = (pkgs.formats.json { }).generate "codex-hooks.json" {
    # kudo puppet-mode wake (yolo only; no-op where kudo-codex-wake is absent).
    hooks.Stop = [{
      hooks = [{
        type = "command";
        command = "command -v kudo-codex-wake >/dev/null 2>&1 && exec kudo-codex-wake; exit 0";
        timeout = 86400;
      }];
    }];
  };
}
