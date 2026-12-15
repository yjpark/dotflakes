{ flake
, pkgs
, ...
}:
let
  system = pkgs.stdenv.hostPlatform.system;
  # Antigravity 2.0 desktop: FHS build on Linux (niri/COSMIC hosts), .app on
  # macOS (sora/mbp; upstream Darwin GUI package is still experimental).
  # nixos-unstable dropped x86_64-darwin, so build mbp's package against the
  # 26.05 nixpkgs-darwin-intel pin via the antigravity overlay.
  antigravityBase =
    if system == "x86_64-darwin"
    then
      (import flake.inputs.nixpkgs-darwin-intel
        {
          inherit system;
          config.allowUnfree = true;
          overlays = [ flake.inputs.antigravity.overlays.default ];
        }).google-antigravity
    else flake.inputs.antigravity.packages.${system}.default;

  # Clash Verge TUN mode is unstable on macOS; inject its HTTP proxy
  # (127.0.0.1:1102) into Antigravity.app's Info.plist LSEnvironment so both
  # Electron and the child daemon/language server inherit it on GUI launch.
  antigravity =
    if pkgs.stdenv.hostPlatform.isDarwin then
      pkgs.runCommand "${antigravityBase.name}-proxy"
        {
          nativeBuildInputs = [ pkgs.python3 ];
        }
        ''
          mkdir -p "$out/Applications"
          cp -a "${antigravityBase}/Applications/Antigravity.app" "$out/Applications/"
          chmod u+w "$out/Applications/Antigravity.app/Contents/Info.plist"
          python3 - "$out/Applications/Antigravity.app/Contents/Info.plist" <<'PY'
          import plistlib, sys
          path = sys.argv[1]
          with open(path, "rb") as f:
              data = plistlib.load(f)
          proxy = "http://127.0.0.1:1102"
          no_proxy = "localhost,127.0.0.1,::1,10.0.0.0/8,172.22.0.0/16,.yjpark.org,.yjpark.zerotier,.yjpark.headscale,.incus"
          env = data.setdefault("LSEnvironment", {})
          for k in ("HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "http_proxy", "https_proxy", "all_proxy"):
              env[k] = proxy
          for k in ("NO_PROXY", "no_proxy"):
              env[k] = no_proxy
          with open(path, "wb") as f:
              plistlib.dump(data, f)
          PY
        ''
    else
      antigravityBase;
in
{
  home.packages = [ antigravity ];
  kudoMcp.enable = true;
}
