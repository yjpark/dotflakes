{ ... }: {
  # Container-specific git config for Bifrost Relay integration.
  # Routes pushes to edger-dev/* and yjpark/* through the local Bifrost git
  # smart-HTTP relays (authenticated via ~/.config/bifrost/git-relay.gitconfig),
  # replacing the legacy OneCLI MITM proxy and global git@ -> https:// rewrite.
  programs.git.settings.url."http://10.100.0.4:8080/relay/git-edger/".pushInsteadOf = [
    "git@github.com:edger-dev/"
    "https://github.com/edger-dev/"
  ];
  programs.git.settings.url."http://10.100.0.4:8080/relay/git-yjpark/".pushInsteadOf = [
    "git@github.com:yjpark/"
    "https://github.com/yjpark/"
  ];

  # Prevent git from prompting for credentials interactively.
  home.sessionVariables.GIT_TERMINAL_PROMPT = "0";
}
