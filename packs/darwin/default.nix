# Shared nix-darwin system defaults for macOS hosts.
{ config, lib, pkgs, ... }:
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
  # nix-darwin only runs its built-in slots, so this must live in postActivation.
  system.activationScripts.postActivation.text = lib.mkAfter ''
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

    # Maintain a marked block in /etc/nix/nix.custom.conf (included by Determinate
    # Nix's /etc/nix/nix.conf) so the primary user is trusted and cache.numtide.com
    # is enabled without untrusted-substituter warnings.
    conf=/etc/nix/nix.custom.conf
    mkdir -p /etc/nix
    tmp=$(mktemp /tmp/nix.custom.conf.XXXXXX)
    if [ -f "$conf" ]; then
      sed '/# BEGIN nix-darwin custom/,/# END nix-darwin custom/d' "$conf" > "$tmp"
    fi
    cat >> "$tmp" <<'EOF'
    # BEGIN nix-darwin custom
    extra-trusted-users = ${config.system.primaryUser}
    extra-substituters = https://cache.numtide.com
    extra-trusted-public-keys = niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g=
    # END nix-darwin custom
    EOF
    if ! cmp -s "$tmp" "$conf" 2>/dev/null; then
      /usr/bin/install -m 0644 "$tmp" "$conf"
      /bin/launchctl kickstart -k system/systems.determinate.nix-daemon 2>/dev/null || true
    fi
    rm -f "$tmp"
  '';
}
