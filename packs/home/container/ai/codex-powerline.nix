{ config
, lib
, pkgs
, ...
}:
let
  nodejs = pkgs.nodejs_24;

  # node-pty 1.1.0 ships prebuilds only for macOS/Windows; on Linux it builds
  # pty.node with node-gyp against nixpkgs' Node headers.
  node-pty = pkgs.stdenv.mkDerivation {
    pname = "node-pty";
    version = "1.1.0";
    src = pkgs.fetchurl {
      url = "https://registry.npmjs.org/node-pty/-/node-pty-1.1.0.tgz";
      hash = "sha256-x1F/GQg93LBfJ2kEaA6ysRprXsq3eLjk5WhabWRbP2A=";
    };
    sourceRoot = "package";
    nativeBuildInputs = [ nodejs pkgs.node-gyp pkgs.python3 pkgs.autoPatchelfHook ];
    buildInputs = [ pkgs.stdenv.cc.cc.lib ];
    nodeAddonApi = pkgs.fetchurl {
      url = "https://registry.npmjs.org/node-addon-api/-/node-addon-api-7.1.1.tgz";
      hash = "sha256-sQRV0VqXfAzRehyw62eeA9k5+O+NQwLrM+H3jazHH4I=";
    };
    dontConfigure = true;
    buildPhase = ''
      runHook preBuild
      mkdir -p node_modules/node-addon-api
      tar xzf $nodeAddonApi -C node_modules/node-addon-api --strip-components=1
      mkdir -p build/Release
      HOME=$PWD node-gyp rebuild --nodedir=${nodejs} --release
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      mkdir -p $out/lib/node_modules/node-pty/build/Release
      cp -r lib package.json typings prebuilds $out/lib/node_modules/node-pty/
      cp build/Release/*.node $out/lib/node_modules/node-pty/build/Release/
      runHook postInstall
    '';
  };

  # The published tarball already contains the bundled dist; only its three
  # runtime imports (node-pty, ws, @xterm/headless) need to be on disk.
  codex-powerline = pkgs.stdenvNoCC.mkDerivation {
    pname = "codex-powerline";
    version = "1.0.7";
    src = pkgs.fetchurl {
      url = "https://registry.npmjs.org/@powerline-dev/codex-powerline-cli/-/codex-powerline-cli-1.0.7.tgz";
      hash = "sha256-zQ9OGQIhOUQNHyL6xNCCbweFw8JX/Zk9qB2mdH3qp34=";
    };
    sourceRoot = "package";
    nativeBuildInputs = [ pkgs.makeWrapper ];
    ws = pkgs.fetchurl {
      url = "https://registry.npmjs.org/ws/-/ws-8.23.3.tgz";
      hash = "sha256-6ZPu4WF6Uq+ze7KN6Ge/8j2Lhs3nZYLYmbQ7Olc9gOM=";
    };
    xtermHeadless = pkgs.fetchurl {
      url = "https://registry.npmjs.org/@xterm/headless/-/headless-6.0.0.tgz";
      hash = "sha256-B+SXCxZ05+9svVfIwXdG6q3NQap99bM2lf1knm7E14o=";
    };
    dontBuild = true;
    installPhase = ''
      runHook preInstall
      mkdir -p $out/libexec/codex-powerline/node_modules/@xterm/headless
      cp -r dist assets configTemplates package.json LICENSE NOTICE AUTHORS CHANGELOG.md \
        $out/libexec/codex-powerline/
      mkdir -p $out/libexec/codex-powerline/node_modules/ws
      tar xzf $ws -C $out/libexec/codex-powerline/node_modules/ws --strip-components=1
      tar xzf $xtermHeadless -C $out/libexec/codex-powerline/node_modules/@xterm/headless --strip-components=1
      cp -r ${node-pty}/lib/node_modules/node-pty $out/libexec/codex-powerline/node_modules/node-pty
      mkdir -p $out/bin
      makeWrapper ${nodejs}/bin/node $out/bin/codex-powerline \
        --add-flags "$out/libexec/codex-powerline/dist/codex-powerline.js"
      runHook postInstall
    '';
  };

  # Launches codex-deepseek under codex-powerline. The launcher runs a local
  # Codex app-server bridge, so point it at the deepseek wrapper for both the
  # app-server and the TUI.
  codex-powerline-deepseek = pkgs.writeShellScriptBin "codex-powerline-deepseek" ''
    export CODEX_POWERLINE_CODEX="${config.home.profileDirectory}/bin/codex-deepseek"
    exec ${codex-powerline}/bin/codex-powerline run "$@"
  '';
in
{
  home.packages = [ codex-powerline codex-powerline-deepseek ];

  # Seed a writable settings file; `codex-powerline configure` edits it in
  # place, so it is not a Nix symlink.
  home.activation.codexPowerlineSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    _cfg="${config.home.homeDirectory}/.config/codex-powerline/settings.json"
    if [ ! -e "$_cfg" ]; then
      run ${pkgs.coreutils}/bin/mkdir -p "$(${pkgs.coreutils}/bin/dirname "$_cfg")"
      run ${pkgs.coreutils}/bin/install -m 0644 ${./codex-powerline.settings.json} "$_cfg"
    fi
  '';
}
