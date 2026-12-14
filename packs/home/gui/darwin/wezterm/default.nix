{pkgs, ...}: {
  programs.wezterm = {
    enable = true;
    extraConfig = builtins.readFile ./wezterm.lua;

    # macOS Dictation never starts in WezTerm before upstream 2658f629
    # ("macos: fix dictation support", #7453, 15 Sep 2026): selectedRange
    # returned NSNotFound, so Dictation bailed out silently. nixpkgs is still on
    # 0-unstable-2026-03-31. Drop this override once nixpkgs passes 2026-09-15.
    package = pkgs.wezterm.overrideAttrs (finalAttrs: old: {
      version = "0-unstable-2026-09-15";
      src = pkgs.fetchFromGitHub {
        owner = "wez";
        repo = "wezterm";
        rev = "2658f629cd7251ce63a1698f238da2585676aa4e";
        fetchSubmodules = true;
        hash = "sha256-wyczCgtZMI8efeAkWoNriKKegsaKPAA0ePFnYHpt39I=";
      };
      cargoDeps = pkgs.rustPlatform.fetchCargoVendor {
        inherit (finalAttrs) src;
        name = "wezterm-${finalAttrs.version}";
        hash = "sha256-GiHuJkkcPKoQpzVKDlbI2eZVj+5Fns/CHKxRtBw39WU=";
      };
    });
  };
}
