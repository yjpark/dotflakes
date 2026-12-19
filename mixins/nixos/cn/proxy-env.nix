{ config, lib, ... }:
# Proxy environment for the daemons that fetch from the internet on their own
# behalf, rather than through a user's shell.
#
# nix-daemon deliberately gets NO declarative proxy here (it had one from
# 2026-10 to 2026-12): when the local proxy backend is healthy the daemon can
# fetch directly, and when it isn't, the operator needs to point the daemon at
# whatever works right now — a rebuild is the wrong tool for that. Manage it
# imperatively with sync-/show-/reset-proxy_nix-daemon
# (packs/home/host/common/scripts/nix/), which write a /run drop-in that
# outranks /etc and evaporates on reboot, returning the daemon to direct.
#
# This lives under cn/ rather than lan/<site> or alongside the clash service
# because it belongs to "this host is behind the CN firewall", which is
# orthogonal to both which LAN a host sits on and whether it runs clash. g1 is
# on no LAN at all but still needs it.
#
# Requires packs/nixos/host/clash for config.clash.proxyUrl. Every host imports
# that pack via packs/nixos/host, so importing cn/ without it fails loudly at
# evaluation rather than silently doing nothing.
let
  proxy = config.clash.proxyUrl;

  # cache.nixos.org is deliberately NOT exempt: direct from CN it measured
  # ~22 KB/s against ~338 KB/s through clash. (The tuna mirror that used to
  # front it was dropped after it started answering 403 for every request.)
  #
  # The private ranges also cover the incus bridge (10.100.0.0/24), inside
  # 10.0.0.0/8.
  #
  # curl has honoured CIDR notation in NO_PROXY since 7.86 — verified here
  # against 8.18 with a dead proxy and a non-matching control — and Go's
  # httpproxy has supported it for longer.
  noProxy = lib.concatStringsSep "," [
    "localhost"
    "127.0.0.1"
    "::1"
    "10.0.0.0/8"
    "100.0.0.0/8"
    "172.22.0.0/16"
    ".yjpark.org"
    ".yjpark.zerotier"
    ".yjpark.headscale"
    ".incus"
  ];

  # Lowercase only, deliberately. curl reads the lowercase names, Nix propagates
  # exactly these into fixed-output derivation builders via impureEnvVars, and
  # Go falls back to lowercase when the uppercase form is absent. NIX_CURL_FLAGS
  # from the old scripts is dropped: modern Nix does not read it.
  env = {
    http_proxy = proxy;
    https_proxy = proxy;
    all_proxy = proxy;
    no_proxy = noProxy;
  };
in
{
  # Caddy and NCPS stay declarative: their upstream fetches are unattended
  # and can't run a manual step, and direct from CN they time out or run slowly.
  # Their local reverse-proxy/upstream destinations are covered by no_proxy,
  # which their Go HTTP transports honour.
  systemd.services.caddy.environment = lib.mkIf config.services.caddy.enable env;
  systemd.services.ncps.environment = lib.mkIf config.services.ncps.enable env;
}
