{
  description = "YJ Park's Home Manager Configuration";

  # Binary cache for llm-agents, for non-NixOS machines (e.g. Ubuntu on WSL)
  # where packs/nixos/common/settings/nix/llm-agents.nix doesn't apply.
  # Honoured only for trusted users; Nix asks once before using it.
  nixConfig = {
    extra-substituters = [ "https://cache.numtide.com" ];
    extra-trusted-public-keys = [ "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g=" ];
  };
  inputs = {
    # Principle inputs (updated by `nix run .#update`)
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    # Temporary pin for tailscale 1.106.4 (fixes WireGuard handshake drop
    # against 1.106.x macOS clients; bean flakes-bsnz). Drop once the main
    # nixpkgs pin ships tailscale >= 1.106.
    nixpkgs-tailscale.url = "github:NixOS/nixpkgs/a349d4b3ce421fa2a68b233bf13609665ebf0884";
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
    flake-parts.url = "github:hercules-ci/flake-parts";


    # Tools
    jig.url = "github:edger-dev/jig";
    hub.url = "github:edger-dev/hub";
    kudo.url = "github:edger-dev/kudo";
    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";

    # Software inputs
    ## https://github.com/Mic92/sops-nix
    sops-nix.url = "github:Mic92/sops-nix";
    sops-nix.inputs.nixpkgs.follows = "nixpkgs";

    ## https://nix-community.github.io/nixvim/index.html
    nixvim.url = "github:nix-community/nixvim";
    nixvim.inputs.nixpkgs.follows = "nixpkgs";
    nixvim.inputs.flake-parts.follows = "flake-parts";

    # https://github.com/Svenum/Solaar-Flake
    solaar.url = "https://flakehub.com/f/Svenum/Solaar-Flake/*.tar.gz";
    solaar.inputs.nixpkgs.follows = "nixpkgs";

    # AI Tools
    llm-agents.url = "github:numtide/llm-agents.nix";
    claude-desktop.url = "github:aaddrick/claude-desktop-debian/218934d14dd19637520a000bd807cb8db3e074cd"; # pinned: newer versions have node-pty permission bug
    kimi-code.url = "github:MoonshotAI/kimi-code";
    cloudflared-nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    # https://github.com/jacopone/antigravity-nix
    antigravity.url = "github:jacopone/antigravity-nix";
    antigravity.inputs.nixpkgs.follows = "nixpkgs";

    # https://github.com/edger-dev/mdbook-beans
    mdbook-beans.url = "github:edger-dev/mdbook-beans";
    mdbook-beans.inputs.nixpkgs.follows = "nixpkgs";

    # the unrealsed v0.10 version is much better
    # https://github.com/idursun/jjui/discussions/319
    jjui.url = "github:idursun/jjui";

    # Need latest niri to support the displaylink
    niri.url = "github:yjpark/niri/fix-display-only-linear-buffers";

    # https://github.com/xremap/nix-flake/blob/master/docs/HOWTO.md#nixos
    xremap-flake.url = "github:xremap/nix-flake";
  };

  outputs = inputs:
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [ "x86_64-linux" "aarch64-linux" "x86_64-darwin" "aarch64-darwin" ];
      _module.args = {
        # Make autowire available as a top-level arg in flake-parts modules
        flakeInputs = inputs // { autowire = inputs.jig.lib.autowire; };
      };
      imports = [
        ./flake/toplevel.nix
        ./flake/nixos-configs.nix
        ./flake/home-configs.nix
        ./flake/activate-home.nix
        ./flake/docs.nix
      ];
    };
}
