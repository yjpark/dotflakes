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
    finder = {
      AppleShowAllExtensions = true;
      AppleShowAllFiles = true;
    };
    NSGlobalDomain = {
      ApplePressAndHoldEnabled = false;
      InitialKeyRepeat = 15;
      KeyRepeat = 2;
    };
  };

  # Maintain a marked headscale block in /etc/hosts (preserving existing
  # ZeroTier entries) so fish ssh/scp completion covers mesh FQDNs (flakes-oq9y).
  system.activationScripts.headscaleHosts.text = ''
    hosts=/etc/hosts
    tmp=$(mktemp /tmp/hosts.nix.XXXXXX)
    if [ -f "$hosts" ]; then
      sed '/# BEGIN nix-darwin headscale/,/# END nix-darwin headscale/d' "$hosts" > "$tmp"
    fi
    cat >> "$tmp" <<'EOF'
    # BEGIN nix-darwin headscale
    100.127.0.1   hub.yjpark.headscale
    100.127.0.2   edger.yjpark.headscale
    100.127.0.3   a13.yjpark.headscale
    100.127.0.4   p2.yjpark.headscale
    100.127.0.5   mbp.yjpark.headscale
    100.127.0.6   sora.yjpark.headscale
    100.127.0.7   pc.yjpark.headscale
    100.127.0.8   g1.yjpark.headscale
    # END nix-darwin headscale
    EOF
    cp "$tmp" "$hosts"
    rm -f "$tmp"
  '';
}
