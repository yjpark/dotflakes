# Home Manager configurations
# Generates username@host entries from mixins/home/hosts/ and mixins/home/containers/
{ inputs, lib, flakeInputs, ... }:
let
  mkSpecialArgs = currentSystem: {
    inherit currentSystem;
    flake = { inputs = flakeInputs; };
  };

  mkHomeConfigs = { baseConfigPath, mixinDir, username }:
    pkgs:
    let
      currentSystem = pkgs.stdenv.hostPlatform.system;
      entries = builtins.readDir (inputs.self + mixinDir);
      hosts = map
        (name:
          if entries.${name} == "regular" then lib.removeSuffix ".nix" name else name
        )
        (builtins.filter (name: name != "default.nix" && name != ".gitkeep")
          (builtins.attrNames entries));
      mkHostModule = host:
        let
          hostPath = if entries ? "${host}.nix" then "/${host}.nix" else "/${host}";
        in
        {
          imports = [ (inputs.self + baseConfigPath) (inputs.self + mixinDir + hostPath) ];
        };
      hostConfigs = lib.listToAttrs (map
        (host:
          lib.nameValuePair "${username}@${host}"
            (inputs.home-manager.lib.homeManagerConfiguration {
              inherit pkgs;
              extraSpecialArgs = mkSpecialArgs currentSystem;
              modules = [ (mkHostModule host) ];
            })
        )
        hosts);
      fallback = {
        ${username} = inputs.home-manager.lib.homeManagerConfiguration {
          inherit pkgs;
          extraSpecialArgs = mkSpecialArgs currentSystem;
          modules = [ (inputs.self + baseConfigPath) ];
        };
      };
    in
    fallback // hostConfigs;

  mkAllConfigs = pkgs:
    (mkHomeConfigs
      {
        baseConfigPath = "/home/yjpark.nix";
        mixinDir = "/mixins/home/hosts";
        username = "yjpark";
      }
      pkgs)
    //
    {
      # WSL (Windows laptop), picked by activate-home when $WSL_DISTRO_NAME is set
      "yjpark@wsl" = inputs.home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        extraSpecialArgs = mkSpecialArgs pkgs.stdenv.hostPlatform.system;
        modules = [ (inputs.self + /home/yjpark-cli.nix) ];
      };
    }
    //
    (mkHomeConfigs
      {
        baseConfigPath = "/home/yj.nix";
        mixinDir = "/mixins/home/containers";
        username = "yj";
      }
      pkgs);
  unfreePackages = [
    "claude-code"
    "vim-plugin-AnsiEsc"
    "google-chrome"
    "obsidian"
    "discord"
    "discord-unwrapped"
    "microsoft-edge"
  ];
in
{
  perSystem = { pkgs, system, ... }: {
    legacyPackages = lib.mkForce {
      homeConfigurations = mkAllConfigs (
        # Nixpkgs 26.11 dropped x86_64-darwin; keep Intel Macs on the last supported rev.
        # Instantiate directly so standalone Home Manager inherits allowUnfreePackages.
        import
          (
            if system == "x86_64-darwin"
            then inputs.nixpkgs-darwin-intel
            else inputs.nixpkgs
          )
          {
            inherit system;
            config.allowUnfreePackages = unfreePackages;
          }
      );
    };
  };
}
