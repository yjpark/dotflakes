{
  # ~/.ssh/config is a read-only home-manager symlink; let the host's
  # diag-grant / diag-ssh push ephemeral per-grant SSH drop-ins into the running container.
  programs.ssh.includes = [ "~/.ssh/config.d/*.conf" ];
}
