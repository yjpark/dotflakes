{ flake, lib, config, ... }:
let
  inherit (flake) inputs;
  inherit (inputs) self;
  baseConfigPath = self + /home/yjpark.nix;
  hostMixinDir = self + /mixins/home/hosts;
  hostname = config.networking.hostName;
  hasHostMixinFile = builtins.pathExists (hostMixinDir + "/${hostname}.nix");
  hasHostMixinDir = builtins.pathExists (hostMixinDir + "/${hostname}");
  hostMixinPath = if hasHostMixinFile then hostMixinDir + "/${hostname}.nix" else hostMixinDir + "/${hostname}";
  hasHostMixin = hasHostMixinFile || hasHostMixinDir;
in
{
  home-manager.users.yjpark = {
    imports = [ baseConfigPath ]
      ++ lib.optional hasHostMixin hostMixinPath;
  };
}
