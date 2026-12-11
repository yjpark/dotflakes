{ pkgs, ... }:
# Common network and system diagnostic tools for all NixOS hosts
# (bean flakes-vubs), so operators and agent sessions have them on hand
# without reaching for `nix shell nixpkgs#...` during live debugging.
{
  environment.systemPackages = with pkgs; [
    # Packet capture, NIC and path diagnostics
    tcpdump
    ethtool
    mtr
    nmap # includes ncat
    iperf3
    dnsutils # dig, host, nslookup

    # Traffic and system inspection
    iftop
    btop
    lsof
    strace

    # Hardware inspection
    smartmontools
    pciutils
    usbutils
  ];
}
