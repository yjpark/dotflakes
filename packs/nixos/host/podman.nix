{ pkgs, ... }: {
  virtualisation.docker.enable = false;

  virtualisation.podman = {
    enable = true;
    dockerSocket.enable = true;
    defaultNetwork.settings.dns_enabled = true;
    extraPackages = [ pkgs.zfs ];
  };

  # Podman 6 uses the V2 registries.conf format (containers-registries.conf(5)).
  virtualisation.containers.registries.settings = {
    registries = {
      search = [ "docker.io" ];
      "localhost:5000".insecure = true;
      "localhost:29003".insecure = true;
    };
  };

  # Note: need to create the zfs mount manually
  # bin/nixos/podman-setup-zfs-storage

  environment.systemPackages = with pkgs; [
    arion
    podman-compose
    podman-tui
    docker-client
    distrobox
  ];

  users.extraUsers.yjpark.extraGroups = [ "podman" ];
}
