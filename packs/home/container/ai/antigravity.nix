{ config
, lib
, pkgs
, ...
}:
let
  agy-powerline = pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "agy-powerline";
    version = "2.1.0";

    src = pkgs.fetchFromGitHub {
      owner = "wassim-azi";
      repo = "agy-powerline";
      tag = "v${finalAttrs.version}";
      hash = "sha256-n8krm6Pw6cgEILhnOhyHMFX/kNIisuTHQAebI1hjVcI=";
    };

    nativeBuildInputs = [ pkgs.makeWrapper ];
    dontBuild = true;

    installPhase = ''
      runHook preInstall
      mkdir -p $out/lib/agy-powerline $out/bin
      cp -r src package.json LICENSE $out/lib/agy-powerline/
      makeWrapper ${pkgs.nodejs_24}/bin/node $out/bin/agy-powerline \
        --add-flags "$out/lib/agy-powerline/src/index.js"
      runHook postInstall
    '';

    meta = {
      description = "Statusline for Google Antigravity CLI (agy)";
      homepage = "https://github.com/wassim-azi/agy-powerline";
      license = lib.licenses.mit;
      mainProgram = "agy-powerline";
    };
  });

  agyPuppet = pkgs.writeShellScriptBin "agy-puppet" ''
    # Antigravity brings its own Google OAuth login and routes directly through
    # host clash; strip OneCLI proxy vars so Google/Antigravity traffic never
    # hits OneCLI.
    unset HTTPS_PROXY HTTP_PROXY https_proxy http_proxy

    # agy's startup folder-trust prompt checks exact paths in settings.json's
    # trustedWorkspaces. Register $PWD (already constrained by puppets.styx cwds
    # or KUDO_NODE_WORKTREE_ROOT) before launching so worktree:true spawns never
    # block on the interactive trust dialog.
    _settings="$HOME/.gemini/antigravity-cli/settings.json"
    _pwd="$(${pkgs.coreutils}/bin/pwd -P)"
    ${pkgs.coreutils}/bin/mkdir -p "$(${pkgs.coreutils}/bin/dirname "$_settings")"
    if [ ! -f "$_settings" ]; then
      printf '{}\n' > "$_settings"
    fi
    _tmp="$(${pkgs.coreutils}/bin/mktemp "$_settings.XXXXXX")"
    if ${pkgs.jq}/bin/jq --arg p "$_pwd" \
      '.trustedWorkspaces = (((.trustedWorkspaces // []) + [$p]) | unique)' \
      "$_settings" > "$_tmp"; then
      ${pkgs.coreutils}/bin/mv "$_tmp" "$_settings"
    else
      ${pkgs.coreutils}/bin/rm -f "$_tmp"
    fi

    exec agy "$@"
  '';
in
{
  home.packages = [ agy-powerline agyPuppet ];

  home.file.".agy-powerline/statusline.config.json" = {
    force = true;
    source = ./agy-powerline.config.json;
  };

  # Install/update the bundled statusline.js into ~/.agy-powerline and wire
  # statusLine into ~/.gemini/antigravity-cli/settings.json without clobbering
  # runtime-managed fields (model, trustedWorkspaces).
  home.activation.agyPowerline = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    export PATH="${lib.makeBinPath [ pkgs.coreutils pkgs.jq ]}:$PATH"
    _install_dir="${config.home.homeDirectory}/.agy-powerline"
    _settings="${config.home.homeDirectory}/.gemini/antigravity-cli/settings.json"
    _meta="$_install_dir/install.json"
    _script="$_install_dir/statusline.js"
    _node="$(readlink -f "${pkgs.nodejs_24}/bin/node")"
    _version="${agy-powerline.version}"

    _needs_init=0
    if [ ! -f "$_script" ] || [ ! -f "$_meta" ] || [ ! -f "$_settings" ]; then
      _needs_init=1
    elif ! jq -e --arg v "$_version" --arg n "$_node" \
      '.version == $v and .node == $n' "$_meta" >/dev/null 2>&1; then
      _needs_init=1
    elif ! jq -e --arg s "$_script" \
      '(.statusLine.command // "") | contains($s)' "$_settings" >/dev/null 2>&1; then
      _needs_init=1
    fi

    if [ "$_needs_init" -eq 1 ]; then
      run ${agy-powerline}/bin/agy-powerline init --yes
    fi
  '';
}
