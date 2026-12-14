# kudo-node as a user service, dialing this host's hub on the incus bridge.
# Used by the incus hosts (pc, edger) and their yolo containers.
{ config, flake, lib, pkgs, ... }:
let
  cfg = config.services.kudo-node;
in
{
  imports = [ flake.inputs.kudo.homeModules.kudo-node ];

  options.services.kudo-node.extraRules = lib.mkOption {
    type = lib.types.lines;
    default = "";
    description = ''
      Additional Styx rules appended to the shared seed (KUDO_NODE_RULES).
      Mixins use this to allow their declared manifest recipes without
      rewriting the seed file.
    '';
  };

  config = {
    kudoMcp = lib.mkIf cfg.enable {
      enable = true;
      package = cfg.package;
      hubAddr = cfg.hubAddr;
      privateKeyFile = cfg.privateKeyFile;
    };

    programs.claude-code.mcpServers = lib.mkIf cfg.enable {
      kudo = {
        command = "${config.kudoMcp.wrapper}/bin/kudo-mcp";
        args = [ ];
        env.KUDO_AGENT_HARNESS = "claude";
      };
    };

    services.kudo-node = {
      enable = true;
      hubAddr = "10.100.0.1:15400";
      privateKeyFile =
        if config.home.username == "yj"
        then "${config.home.homeDirectory}/.config/kudo/hub.key"
        else "/run/secrets/kudo-hub-user.key";
      # Every node runs governed: these argvs run without asking; anything else
      # waits for a verdict in the console (30 minutes, then denied).
      # extraRules (from other mixins) is appended after the shared seed.
      environment.KUDO_NODE_RULES = "${
        pkgs.writeText "kudo-node-rules.styx" ''
          ${builtins.readFile ./kudo-node-rules.styx}
          ${cfg.extraRules}
        ''
      }";
    };

    systemd.user.services.kudo-node.Service.EnvironmentFile = [
      "-%h/.config/kudo/hub.env"
      "-/run/secrets/kudo-hub-user.env"
    ];
  };
}
