{ pkgs, config, flake, lib, ... }:
# OneCLI is an open-source MITM proxy gateway for AI agent credential management.
# Agents use placeholder API keys; OneCLI intercepts HTTPS and injects real credentials.
#
# OneCLI runs in the dedicated incus container at 10.100.0.2:
#   Dashboard:  http://10.100.0.2:10254
#   Proxy:      http://10.100.0.2:10255  (set HTTPS_PROXY in agent containers)
#
# AUTH_MODE=local means OneCLI auto-creates a hardcoded local admin (admin@localhost)
# with no OAuth setup needed. The seeder fetches the API key automatically via
# GET /api/user/api-key — no manual bootstrap required.
#
# Container proxy setup is declared in packs/nixos/container/onecli-proxy.nix.
# Secret injection config and reseed logic live in onecli-reseed.bash.
let
  scripts = flake.inputs.autowire.gatherScriptPackages_bash pkgs ./.;
in
{
  # SOPS secrets for seeding
  sops.secrets."onecli-secrets" = {
    sopsFile = ../secrets/onecli-secrets.txt;
    format = "binary";
  };

  # Listed on the host hub page (mixins/nixos/services/incus-ingress).
  ingress.services.onecli = {
    title = "OneCLI";
    group = "Agents";
    upstream = "10.100.0.2:10254";
  };

  # Maintenance scripts (onecli-push-ca, onecli-list-secrets, onecli-reseed, etc.) co-located here
  environment.systemPackages = scripts;

  # What packs/nixos/container/onecli-proxy.nix and the push scripts have long
  # documented: after every switch, refresh the OneCLI CA cert and the
  # authenticated proxy URL in agent containers and on this host. One direction
  # only — OneCLI never depends on this; it boots self-sufficient and this
  # service only reads its API and writes files.
  #
  # On a host where the onecli container has not been launched yet
  # (one-time, manual: incus-launch-onecli), this exits quietly instead of
  # retrying forever; once the container is up, the next run (switch, or
  # `systemctl start onecli-seed-secrets`) seeds everything.
  systemd.services.onecli-seed-secrets = {
    description = "Seed OneCLI CA + proxy auth into agent containers and host";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    path = scripts ++ (with pkgs; [ curl jq incus coreutils ]);
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      Restart = "on-failure";
      RestartSec = 60;
    };
    script = ''
      if ! incus list --format csv -c n,s | grep -q '^onecli,Running'; then
        echo "onecli container not running; nothing to seed"
        exit 0
      fi

      # OneCLI takes a while to boot postgres + first-run setup.
      for _ in $(seq 1 60); do
        if curl -sf http://10.100.0.2:10254/api/user/api-key > /dev/null; then
          break
        fi
        sleep 2
      done

      onecli-push-ca
      onecli-push-proxy-auth
    '';
  };
}
