{ lib, ... }: {
  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

  networking.hostName = "bifrost";
  users.users.yj.linger = true;
}
