{ flake, pkgs, lib, ... }: {
  home.packages = with pkgs; [
    # Most useful
    ripgrep # rg
    fd
    just
    shadowenv
    omnix
    mdbook
  ] ++ lib.optional
    (pkgs.stdenv.hostPlatform.system != "x86_64-darwin"
      && flake.inputs.mdbook-beans.packages ? ${pkgs.stdenv.hostPlatform.system})
    flake.inputs.mdbook-beans.packages.${pkgs.stdenv.hostPlatform.system}.default ++ [

    # Basic utils
    sd # sed alternative
    gnused # sed
    dust # du alternative
    dysk # df alternative
    procs # ps alternative
    pv # add progress bar for console apps
    witr # ps and port utils
    htop

    # Network utils
    axel
    curl
    wget
    inetutils
    dig
    doggo # dig alternative
    # rustnet

    # Secret
    age

    # Git tools
    tig
    tokei # source line calculater

    mmv
  ];
}
