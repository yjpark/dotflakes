{ config, flake, lib, pkgs, ... }: {
  home.sessionVariables.KIMI_CODE_NO_AUTO_UPDATE = "1";

  programs.fish.shellAbbrs.k = "kimi --yolo";

  # kimi-code follows nixpkgs (26.11), which dropped x86_64-darwin support.
  home.packages = lib.optionals (pkgs.stdenv.hostPlatform.system != "x86_64-darwin") [
    flake.inputs.kimi-code.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];

  home.file = lib.optionalAttrs config.kudoMcp.enable {
    ".kimi-code/mcp.json".text = builtins.toJSON {
      mcpServers.kudo = {
        command = "${config.kudoMcp.wrapper}/bin/kudo-mcp";
        args = [ ];
        env.KUDO_AGENT_HARNESS = "kimi";
      };
    };
  };
}
