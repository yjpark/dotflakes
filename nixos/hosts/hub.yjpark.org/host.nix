{ lib, pkgs, ... }:

let
  authorizedKeys = [
    "ecdsa-sha2-nistp521 AAAAE2VjZHNhLXNoYTItbmlzdHA1MjEAAAAIbmlzdHA1MjEAAACFBAGcPrgir2t1e1XRKcR8Pc0qUPRx2mhOHVdm5htMxNvT2/S3saXoY3px1pPH2tn3xan4SezfhpUZ7nwHnZwRcU/gHQHavZp0NhVL0zXBjj9TJwI323n7ND3C/1D+5cf7vg/PQpqf4tjBfN4gUPx2kp6Wa7c7ykVxv2upegQlyydPL1W1mA== yjpark-desktop_2020-09-14"
    "ecdsa-sha2-nistp521 AAAAE2VjZHNhLXNoYTItbmlzdHA1MjEAAAAIbmlzdHA1MjEAAACFBACKdEBO0wXvyuZCCXqpSu3Q+9Kevmqytqf3o5tCajj6wpGQOrlCRHC9WE17WV1rwo8JiRVm/LgUuNGzdzeo3KKqnQCpXyYsw4LB3wxCqyaet7tupDGoyqi3Oyade//DbB7yEU91GBezRhSqEZincmr01Jn1VBxcR+1KufGRJKHPPfvY/w== yjpark-g1_2020-09-16"
    "ecdsa-sha2-nistp521 AAAAE2VjZHNhLXNoYTItbmlzdHA1MjEAAAAIbmlzdHA1MjEAAACFBAAwb1fKIbHSGY1xdIb+vu5bOulrnoZdvXa6x/CmOHSOpjxapMtnrH5lBOwnNWvJ3Fbt5QY7m2fJDXyy7C6rbri7iwE4X3LvQh1eyMuEIYRkuzQTK2cstD4pqBgW0zqcAMpp929F+jm4WWpl+eLFLTUZLaB78wSVK6fgJczODLGtd2dEfA== yjpark-ipad-pro-11_2022-02-17"
    "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQDeu37LVryVQqQHc+7WIHWHD0rdkbFNvuiZcWEjCD5odkMIft7uTxdwuy9gj/9qy62Qa+4MuBOf3Z5Z4VEmU+2ptgiPO8mHw1b1Du4BJMdOQbXSIKdhfxDelZ3+GUV8w/9prnW196NIJDblhaOJPHJYGAmQtVoYKJ1AGiPlD/bUP0ZmiiAxs1TnOsnOHA75gfIqGrtcaIHtbgdzyx52LpAg2BgG1id4gGM09osXc0jHHlzT2GdcJtHsQhaF48MLoRtis1lz1p9gI3M4UczmWoFKK5Trfu4jkjCFZApaL+RjfAOz/lTUIzwf0F3Nskpv3wWmfGYw0leciXGD634v5pRl yjpark_mbp_2016-11-10"
    "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQCi7njMNFh4AMAONEZcKLAFQV5Ir5EUBzLt5YJni4E33ujdMbJzj6u3VKg3yNaHiMVgVFvE8D087ANBL3dAgu2B0aasusYkeOTI8krjTAT0qdVEE6Kb8u1zjJTWmZ6i8QS1EYJu50SzNh2yPp8MWo7YU3/WI4n6qZqUfouubdL9l2hrfrzhcRCxVamtX37Uxc9HfQOCZsMk9p3SZUszASOysmFazrbBrrLDBnGjbx1dHp09z56GFlmOyavyBY/OWDctu1xYPJOmukTPKoLySBFfdxpmUK03+BsfWVVV3QAYe5lZr0c4o/bwIHsBTTHOPV6vbhTuw8QJ+btldtBwkE9h yjpark_office_2016-11-31"
    "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQC/qshPgTnY/dfPdM8LVKfevnKvszBCeNv31tFD7QMGyuWL1j0myBaSFW3gQ7actBK0Wn6lltRPewONUDD/byJE+I5tUr8YtwZB4V6Hje1tcACIj8QzOSLWWbpxEYk0w37qWBIz63YePv0R4jM2BkUd6oGtYkuzMyk5xZKj1KUgeJ+SNAc0eNNRa+nJNoAWetv44pPFER3Wwv56bcUhjwvPMi+dLszR4KcdaAoJPQcPgK+pneyGDldI1XFjaF6EYIOXVvjDgYcocbM+ZM1NM6VsoXQrIdwzvuoxYX4Lcqx9fmY7wzXpj0MEj1xMQF9Zo5ctvmhlrRUnDu5DQJjfnNcuDZ25WNtsWF2tJFyhezB0Jv7PusD+8D+1whNdSWlNH2MnNt9SZIDcQNE7BFspsl87SDl76YF0uFAnO256M7x648KJJsuZBKhONFWaCgmCEVkMGgBrhszuhYfLQ9ImME+4flS/TIWkxbOCZ5TZwVjeCH5c7aP6/ZoZgdvFu5bXu8= yjpark_my_2024-12-12"
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHx49952O1xbZwGhVDvCGTtzirDV7IJD98rzQVJEhhjK yjpark_my_2024-12-26"
    "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBGUSSZWhcX5f5akPYAmLjiprFaEuR7NOA4FZlOxWImGeyN7BPaH68JuAmJJrcFOcndaewzUBrH4WTuOezJvahMM= yjpark-iPhone16e"
    "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBBhpeQnlh184/pV7KvtwK27cFHDUjcRiJ5jMXtbRiBBxy9oBSoYl7q2T8CqL+qmKzQANjzLGV8gldSnjkFZYRjo= yjpark-Flip7FE"
  ];
in
{
  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

  networking.hostName = lib.mkForce "hub";

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  boot.tmp.cleanOnBoot = true;
  zramSwap.enable = true;

  programs.mosh.enable = true;

  services.logrotate.checkConfig = false;

  services.zerotierone.enable = true;

  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = true;
    extraConfig = ''
      Match User tunnel
        AllowAgentForwarding no
        AllowTcpForwarding remote
        PasswordAuthentication no
        PermitTTY no
        PermitTunnel no
        PermitUserRC no
        X11Forwarding no
    '';
  };

  programs.ssh = {
    extraConfig = ''
      Host pc
        HostName 127.0.0.1
        HostKeyAlias pc
        Port 22022
        User yjpark

      Host edger
        HostName 127.0.0.1
        HostKeyAlias edger
        Port 22023
        User yjpark

      # TODO(flake-x5iq): a13's tunnel — uncomment once a13's host ed25519
      # key is added to knownHosts.a13 and the tunnel user below.
      # Host a13
      #   HostName 127.0.0.1
      #   HostKeyAlias a13
      #   Port 22024
      #   User yjpark
    '';
    knownHosts.pc.publicKey =
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIASBlQzc+1V8pUncXDIY/XqqCZdM/79LQc2ah+FDvQO2";
    knownHosts.edger.publicKey =
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDhXHLx+WkKlMJ1yHQzSNZ2BJg2cSsrW2HfjfF7Dd2dW";
    # TODO(flake-x5iq): from `cat /etc/ssh/ssh_host_ed25519_key.pub` on a13
    # knownHosts.a13.publicKey = "ssh-ed25519 AAAA...";
  };

  users.users.tunnel = {
    isSystemUser = true;
    group = "tunnel";
    home = "/var/empty";
    shell = pkgs.coreutils + /bin/false;
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDhXHLx+WkKlMJ1yHQzSNZ2BJg2cSsrW2HfjfF7Dd2dW"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIASBlQzc+1V8pUncXDIY/XqqCZdM/79LQc2ah+FDvQO2"
      # TODO(flake-x5iq): a13's /etc/ssh/ssh_host_ed25519_key.pub
    ];
  };
  users.groups.tunnel = { };

  users.users.yjpark = {
    isNormalUser = true;
    description = "YJ Park";
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keys = authorizedKeys;
  };

  users.users.root.openssh.authorizedKeys.keys = authorizedKeys ++ [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILuNmOiYOvLODHzHXC7jzzoZ21IMos9svQD+ibTyZ1ab edger-hub-deploy"
  ];

  security.sudo.wheelNeedsPassword = false;

  system.stateVersion = lib.mkForce "26.05";
}
