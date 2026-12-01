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
}
