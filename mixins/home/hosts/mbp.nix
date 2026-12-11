{ pkgs, ... }:
# MacBook Pro (mbp, 100.127.0.5 on headscale; bean flakes-z6d6).
#
# System-level services (Tailscale.app Network Extension joined to
# https://headscale.yjpark.org) are managed on macOS directly; standalone
# Home Manager activates the headless CLI + cross-platform GUI common packs
# via `mise run _activate-home` (hostname -s = mbp -> yjpark@mbp).
{
  home.packages = with pkgs; [
    # Extra network diagnostics beyond macOS builtins (tcpdump, lsof, netstat)
    # and the shared common pack (curl, dig, doggo).
    mtr
    nmap
    iperf3
  ];
}
