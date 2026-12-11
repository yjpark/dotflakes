{ pkgs, ... }:
# sora (空, "sky") — Apple Silicon Mac mini on macOS; bean flakes-46vk.
#
# Standalone Home Manager profile (yjpark@sora) until nix-darwin is bootstrapped.
# Network diagnostics beyond macOS builtins (tcpdump, lsof, netstat) and the
# shared common pack (curl, dig, doggo).
{
  home.packages = with pkgs; [
    mtr
    nmap
    iperf3
  ];
}
