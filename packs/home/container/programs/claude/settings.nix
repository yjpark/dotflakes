{
  config,
  ...
}: {
  home.sessionVariables = {
    CLAUDE_CODE_NEW_INIT = "1";
    CLAUDE_CODE_NO_FLICKER = "1";
    #CLAUDE_CODE_DISABLE_ALTERNATE_SCREEN = "1";
  };

  programs.claude-code = {
    enable = true;
    # External MCP servers (monitoring, cloudflare, ...) are not configured
    # globally: they live in ~/agents/hands, whose project-scoped config loads
    # only for sessions started there. kudo-node adds the global kudo MCP.
  };
}
