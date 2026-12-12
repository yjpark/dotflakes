# Shared nix-darwin system defaults for macOS hosts.
{ pkgs, ... }:
{
  # sora uses the Determinate Systems installer (determinate-nixd); let it own
  # the daemon and /etc/nix/nix.conf rather than fighting over them.
  nix.enable = false;

  environment.systemPackages = with pkgs; [
    mtr
    nmap
    iperf3
  ];

  system.defaults = {
    dock.autohide = true;
    finder.AppleShowAllExtensions = true;
    NSGlobalDomain = {
      ApplePressAndHoldEnabled = false;
      InitialKeyRepeat = 15;
      KeyRepeat = 2;
    };
  };
}
