{ ... }:
# Bifrost MCP & LLM gateway running in the dedicated incus container at 10.100.0.4:
#   Web UI:  http://10.100.0.4:8080      (https://bifrost.<host>.yjpark.org)
#   MCP:     http://10.100.0.4:8080/mcp  (https://bifrost.<host>.yjpark.org/mcp)
{
  imports = [ ./bifrost-seed.nix ];

  # Listed on the host hub page (mixins/nixos/services/incus-ingress).
  ingress.services.bifrost = {
    title = "Bifrost";
    group = "Agents";
    upstream = "10.100.0.4:8080";
  };
}
