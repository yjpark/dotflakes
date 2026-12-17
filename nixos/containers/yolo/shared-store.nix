{ config, lib, ... }:
# Use the host's /nix/store and nix-daemon inside the yolo Incus container
# (bean flakes-f069; host side: mixins/nixos/services/incus-shared-store).
#
# Keep disabled until YJ's maintenance window: on edger, run
#   sudo incus-yolo-attach-shared-store yolo
#   sudo systemctl start incus-yolo-gc-roots.service
# then restart yolo and switch. Masking the local daemon before the host
# socket is proxied would leave the container without a Nix daemon.
{
  options.services.incus-shared-store.enable = lib.mkEnableOption
    "sharing the host's read-only /nix/store and nix-daemon socket";

  config = lib.mkIf config.services.incus-shared-store.enable {
    # The host's daemon socket is proxied to /nix/var/nix/daemon-socket/socket;
    # never start a local daemon that would try to bind or unlink that socket.
    nix.daemon.enable = false;
    # /nix/store is a read-only bind mount of the host's store.
    nix.optimise.automatic = false;
    # Put `store = daemon` in /etc/nix/nix.conf so root/sudo (which drops the
    # NIX_REMOTE env var) also uses the host daemon instead of opening the
    # local store and trying to remount /nix/store writable (EPERM in LXC).
    nix.settings.store = "daemon";
    environment.variables.NIX_REMOTE = "daemon";
    # OpenSSH rejects Include'd files owned by nobody:nogroup (the shared host
    # /nix/store UID inside an unprivileged container), so drop systemd-ssh-proxy's
    # /nix/store Include from /etc/ssh/ssh_config.
    programs.ssh.systemd-ssh-proxy.enable = false;
  };
}
