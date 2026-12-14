{ ... }: {
  # Bifrost (maximhq/bifrost) MCP & LLM gateway running as a Podman OCI
  # container with --network=host so it binds directly on 10.100.0.4:8080.
  #
  # Static IP: set via `incus config device override bifrost eth0 ipv4.address=10.100.0.4`
  # Web UI:    http://10.100.0.4:8080  (https://bifrost.<host>.yjpark.org)
  # MCP:       http://10.100.0.4:8080/mcp (https://bifrost.<host>.yjpark.org/mcp)
  # Data:      /var/lib/bifrost -> /app/data (SQLite + config.json)

  # Bifrost runs as UID:GID 1000:0 inside the OCI image and requires /app/data writable.
  systemd.tmpfiles.rules = [ "d /var/lib/bifrost 0775 1000 root -" ];

  virtualisation.podman.enable = true;
  virtualisation.oci-containers.backend = "podman";

  virtualisation.oci-containers.containers.bifrost = {
    image = "docker.io/maximhq/bifrost:latest";
    environment = {
      APP_HOST = "0.0.0.0";
      APP_PORT = "8080";
    };
    volumes = [ "/var/lib/bifrost:/app/data" ];
    extraOptions = [ "--network=host" ];
  };

  # Wait for mihomo (mixins/nixos/services/egress-proxy.nix): the nftables
  # REDIRECT is installed before network-pre.target, so until mihomo is
  # listening every outbound connection — including the image pull — is
  # redirected to a closed port and refused.
  systemd.services.podman-bifrost = {
    after = [ "mihomo.service" ];
    wants = [ "mihomo.service" ];
    restartIfChanged = false;
  };

  # Expose Bifrost Web UI and Streamable HTTP MCP gateway in the container's LAN zone.
  services.firewalld.services.bifrost = {
    ports = [
      { port = 8080; protocol = "tcp"; }
    ];
  };
  services.firewalld.zones.lan.services = [ "bifrost" ];
}
