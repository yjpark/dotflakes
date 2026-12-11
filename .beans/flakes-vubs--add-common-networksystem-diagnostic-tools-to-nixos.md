---
# flakes-vubs
title: Add common network/system diagnostic tools to NixOS hosts and macOS
status: completed
type: feature
priority: normal
created_at: 2026-12-11T14:24:44Z
updated_at: 2026-12-11T14:26:50Z
---

Install a standard set of diagnostic tools on all NixOS hosts (via packs/nixos/host/ or mixins/nixos/settings/) and the macOS Home Manager host profile so agents and operators don't have to rely on 'nix shell nixpkgs#...' during live diagnosis.

Motivation: while debugging MBP Tailscale handshakes on 2026-12-11, edger had no tcpdump installed and required 'sudo nix shell nixpkgs#tcpdump'.

## Proposed package set (NixOS host pack)
- Packet / network: tcpdump, ethtool, mtr, nmap (ncat), iperf3, dnsutils (dig), doggo, whois, socat, netcat-gnu
- Interface / traffic: iproute2 (already in base), iptraf-ng or bmon, iftop
- System / process: lsof, strace, htop/btop, pciutils, usbutils, smartmontools (check if already present in packs/nixos/host)

## Checklist
- [x] Audit existing packages in packs/nixos/host/ and mixins/nixos/settings/ to avoid duplicates
- [x] Add missing tools to the shared NixOS host pack (packs/nixos/host/packages/diag.nix) and verify edger toplevel evaluation
- [x] Add macOS-equivalent CLI tools (mtr, nmap, iperf3) to the yjpark@mbp Home Manager profile and verify x86_64-darwin evaluation

## Summary of Changes
Added packs/nixos/host/packages/diag.nix (tcpdump, ethtool, mtr, nmap, iperf3, dnsutils, iftop, btop, lsof, strace, smartmontools, pciutils, usbutils) for all NixOS hosts, and mtr/nmap/iperf3 to mixins/home/hosts/mbp.nix for macOS (which already ships tcpdump/lsof/netstat and gets curl/dig/doggo from the common pack).
