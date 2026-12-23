# Shared kudo-mcp shim wrapper + Antigravity MCP & skills wiring.
#
# - Hosts/containers with `services.kudo-node` (pc, edger, yolo) configure this
#   via mixins/home/settings/kudo-node.nix to dial their local bridge hub.
# - GUI hosts without a local kudo-node (sora, mbp, etc.) enable shim-only mode
#   via packs/home/gui/common/ai.nix, dialing wss://hub.yjpark.org with the
#   user's ~/.config/kudo/hub.env and ~/.config/kudo/hub.key.
{ config, flake, lib, pkgs, ... }:
let
  cfg = config.kudoMcp;
  system = pkgs.stdenv.hostPlatform.system;

  # kudo's flake follows nixpkgs-unstable (26.11), which dropped x86_64-darwin.
  # Build just kudo-shim against the host pkgs (nixpkgs-darwin-intel, 26.05) via crane.
  defaultPackage =
    if system == "x86_64-darwin" then
      let
        craneLib = flake.inputs.jig.inputs.crane.mkLib pkgs;
      in
      craneLib.buildPackage {
        pname = "kudo-shim";
        src = craneLib.cleanCargoSource flake.inputs.kudo;
        cargoExtraArgs = "--package kudo-shim";
        doCheck = false;
        strictDeps = true;
        buildInputs = [ pkgs.libiconv ];
      }
    else if pkgs.stdenv.hostPlatform.isDarwin then
    # kudo's job_tools::a_jobs_resource_use_is_readable_over_the_mesh test fails on macOS.
      flake.inputs.kudo.packages.${system}.kudo.overrideAttrs { doCheck = false; }
    else
      flake.inputs.kudo.packages.${system}.kudo;

  kudo-mcp = pkgs.writeShellApplication {
    name = "kudo-mcp";
    runtimeInputs = [ pkgs.coreutils ]
      ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.gawk ];
    text = ''
      if [ -z "''${KUDO_SESSION_ID:-}" ]; then
        if [ -r "/proc/$PPID/stat" ]; then
          parent_start=$(awk '{print $22}' "/proc/$PPID/stat")
        else
          parent_start=$(/bin/ps -o lstart= -p "$PPID" 2>/dev/null || true)
        fi
        KUDO_SESSION_ID=$(printf '%s' "$PPID:$parent_start:$PWD" | sha256sum | cut -d ' ' -f1)
        export KUDO_SESSION_ID
      fi
      set -a
      for env_file in "$HOME/.config/kudo/hub.env" /run/secrets/kudo-hub-user.env; do
        if [ -r "$env_file" ]; then
          # shellcheck disable=SC1090
          . "$env_file"
        fi
      done
      set +a
      export NODE_ID="''${NODE_ID:-$(uname -n | cut -d. -f1)}"
      export KUDO_HUB_ADDR="''${KUDO_HUB_ADDR:-${cfg.hubAddr}}"
      ${lib.optionalString (cfg.privateKeyFile != null) ''
        export HUB_PRIVATE_KEY_FILE="''${HUB_PRIVATE_KEY_FILE:-${cfg.privateKeyFile}}"
      ''}
      exec ${cfg.package}/bin/kudo-shim "$@"
    '';
  };

  # kudo's harness-neutral skills, linked into Antigravity's and Kimi Code's
  # global skills roots. Auto-discovered from the kudo flake (same set as the
  # Claude Code install). Linking into ~/.kimi-code/skills also ensures Kimi
  # loads upstream kudo-puppet-enter before falling back to ~/.agents/skills,
  # where Codex stages its Stop-hook override.
  kudoSkillsDir = flake.inputs.kudo + "/.claude/skills";
  kudoSkills = lib.attrNames (
    lib.filterAttrs (_: type: type == "directory") (builtins.readDir kudoSkillsDir)
  );
in
{
  options.kudoMcp = {
    enable = lib.mkEnableOption "kudo-mcp shim wrapper and Antigravity MCP config";

    package = lib.mkOption {
      type = lib.types.package;
      default = defaultPackage;
      description = "Package providing bin/kudo-shim.";
    };

    hubAddr = lib.mkOption {
      type = lib.types.str;
      default = "wss://hub.yjpark.org";
      description = "Default KUDO_HUB_ADDR when not overridden by hub.env.";
    };

    privateKeyFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = "${config.home.homeDirectory}/.config/kudo/hub.key";
      description = "Default HUB_PRIVATE_KEY_FILE when not overridden by hub.env.";
    };

    wrapper = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      default = kudo-mcp;
      description = "Generated kudo-mcp wrapper package.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package kudo-mcp ];

    home.file = (builtins.listToAttrs
      (lib.concatMap
        (name: [
          {
            name = ".gemini/config/skills/${name}";
            value = {
              source = kudoSkillsDir + "/${name}";
              recursive = true;
            };
          }
          {
            name = ".kimi-code/skills/${name}";
            value = {
              source = kudoSkillsDir + "/${name}";
              recursive = true;
            };
          }
        ])
        kudoSkills)) // {
      ".gemini/config/mcp_config.json" = {
        force = true;
        text = builtins.toJSON {
          mcpServers = {
            kudo = {
              command = "${kudo-mcp}/bin/kudo-mcp";
              args = [ ];
              env.KUDO_AGENT_HARNESS = "agy";
            };
          };
        };
      };
      # Report per-tool progress for agy puppets (inert outside puppet mode).
      ".gemini/config/hooks.json".source =
        (pkgs.formats.json { }).generate "agy-kudo-puppet-hooks.json" {
          kudo-puppet = {
            PostToolUse = [{
              matcher = "*";
              hooks = [{
                type = "command";
                command = "command -v kudo-shim >/dev/null 2>&1 && exec kudo-shim puppet notify post-tool-use; printf '{}'";
                timeout = 10;
              }];
            }];
          };
        };
    };
  };
}
