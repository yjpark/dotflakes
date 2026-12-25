# The RFC-0008 fleet console on the incus hosts, dialing this host's private hub
# on the incus bridge (`10.100.0.1:15400`). Served on the host hub page as
# https://fleet.<host>.yjpark.org through incus-ingress.
{ config, flake, ... }:
{
  imports = [ flake.inputs.tsui.nixosModules.hub-console ];

  services.hub-console = {
    enable = true;
    hubAddr = "10.100.0.1:15400";
    listenAddr = "127.0.0.1:8090";
    environmentFile = [ config.sops.secrets."hub.env".path ];
  };

  # The console reads HUB_AUTH_TOKEN from hub.env; systemd loads EnvironmentFile
  # as root before dropping to User = "hub-console".
  systemd.services.hub-console.after = [ "hub.service" ];

  ingress.services.fleet = {
    title = "Fleet Console";
    group = "Infra";
    upstream = "127.0.0.1:8090";
  };
}
