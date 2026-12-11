# Logitech device manager — use Solaar to set scroll wheel to ratchet mode
# to prevent accidental tab switching in Chrome when moving the mouse over the tab bar.
# Uses the native NixOS programs.solaar module (nixpkgs >= 26.11).
{ pkgs, ... }: {
  programs.solaar = {
    enable = true;
    userService = {
      enable = true;
      window = "hide";
    };
  };
  services.udev.packages = [ pkgs.solaar ];
  hardware.logitech.wireless.enable = true;
}
