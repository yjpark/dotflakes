{ pkgs, config, flake, lib, ... }:
# Share the host's /nix/store and nix-daemon with Incus NixOS containers (yolo).
# Design: bean flakes-f069.
#
# Host-side pieces:
#   systemd.tmpfiles.rules          pins each container's evaluated NixOS system
#                                   as a direct host GC root, making its closure
#                                   part of the host system closure.
#   incus-yolo-attach-shared-store  idempotently adds the read-only nix-store
#                                   disk device and nix-daemon-socket proxy
#                                   device to a container (takes effect on next
#                                   restart).
#   incus-yolo-gc-roots             registers the container's system and user
#                                   profiles under /nix/var/nix/gcroots/incus-*
#                                   so host GC never deletes container paths.
#   incus-yolo-gc-roots.timer       refreshes those GC roots every 2 minutes.
#
# The container side is gated by services.incus-shared-store.enable (see
# nixos/containers/yolo/shared-store.nix) and only takes effect once the host
# devices are attached and the container has been restarted.
let
  scripts = flake.inputs.autowire.gatherScriptPackages_bash pkgs ./.;
  scriptExe =
    name:
    lib.findFirst (s: s.name == name) (throw "script ${name} not found in ./.") scripts;
  containerSystem =
    name:
    flake.inputs.self.nixosConfigurations.${name}.config.system.build.toplevel;
in
{
  options.services.incus-shared-store.containers = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ "yolo" ];
    description = "Incus containers whose Nix profiles are kept as host GC roots.";
  };

  config = {
    environment.systemPackages = scripts;

    systemd.tmpfiles.rules = map
      (name: "L+ /nix/var/nix/gcroots/incus-${name}-system - - - - ${containerSystem name}")
      config.services.incus-shared-store.containers;

    systemd.services.incus-yolo-gc-roots = {
      description = "Sync Incus container Nix profiles into host GC roots";
      after = [ "incus.service" ];
      path = [ pkgs.coreutils pkgs.incus ];
      serviceConfig.Type = "oneshot";
      script = ''
        exec ${scriptExe "incus-yolo-gc-roots"}/bin/incus-yolo-gc-roots ${lib.escapeShellArgs config.services.incus-shared-store.containers}
      '';
    };

    systemd.timers.incus-yolo-gc-roots = {
      description = "Periodically refresh Incus container Nix GC roots";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "2min";
        OnUnitActiveSec = "2min";
        AccuracySec = "15s";
        Unit = "incus-yolo-gc-roots.service";
      };
    };
  };
}
