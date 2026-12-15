{ config, lib, ... }:
{
  # ~/.ssh/config is a read-only home-manager symlink; let the host's
  # diag-grant / diag-ssh push ephemeral per-grant SSH drop-ins into the running container.
  programs.ssh.includes = [ "~/.ssh/config.d/*.conf" ];

  # With the host's shared /nix/store mounted read-only (flakes-f069), store
  # paths appear as nobody:nogroup inside the unprivileged container. OpenSSH
  # rejects ~/.ssh/config unless it is owned by the user or root, so materialize
  # the generated config out of /nix/store as a 0600 file owned by the user.
  home.file.".ssh/config".force = true;
  home.activation.materializeSshConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    _cfg="${config.home.homeDirectory}/.ssh/config"
    if [ -L "$_cfg" ]; then
      run cp -L "$_cfg" "$_cfg.tmp"
      run chmod 0600 "$_cfg.tmp"
      run mv -f "$_cfg.tmp" "$_cfg"
    fi
  '';
}
