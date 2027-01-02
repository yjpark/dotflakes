# Bifrost remote client credentials on p2, pointing at edger's Bifrost gateway
# (https://bifrost.edger.yjpark.org) with p2's dedicated virtual key.
{ config, ... }:
{
  systemd.tmpfiles.rules = [
    "d /home/yjpark/.config/bifrost 0700 yjpark users -"
  ];

  sops.secrets."bifrost/p2_virtual_key" = {
    sopsFile = ../../../mixins/nixos/services/secrets/bifrost.yaml;
    key = "p2_virtual_key";
  };

  sops.templates."p2-bifrost-vk.env" = {
    path = "/home/yjpark/.config/bifrost/vk.env";
    owner = "yjpark";
    group = "users";
    mode = "0400";
    content = ''
      BIFROST_URL=https://bifrost.edger.yjpark.org
      BIFROST_VK=${config.sops.placeholder."bifrost/p2_virtual_key"}
    '';
  };

  sops.templates."p2-bifrost-git-relay.gitconfig" = {
    path = "/home/yjpark/.config/bifrost/git-relay.gitconfig";
    owner = "yjpark";
    group = "users";
    mode = "0400";
    content = ''
      [http "https://bifrost.edger.yjpark.org/relay/"]
        extraHeader = x-bf-vk: ${config.sops.placeholder."bifrost/p2_virtual_key"}
    '';
  };
}
