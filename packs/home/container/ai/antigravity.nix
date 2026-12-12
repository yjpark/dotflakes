{ config
, flake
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

  kudoMcp = lib.optionalAttrs (lib.attrByPath [ "services" "kudo-node" "enable" ] false config) {
    kudo = {
      command = "${config.home.profileDirectory}/bin/kudo-mcp";
      args = [ ];
      env.KUDO_AGENT_HARNESS = "agy";
    };
  };

  # kudo's harness-neutral skills (puppet mode), linked into agy's global
  # skills root. Same list as the Claude Code install; filtered by existence
  # so an older kudo pin still evaluates.
  kudoSkills = builtins.filter
    (name: builtins.pathExists (flake.inputs.kudo + "/.claude/skills/${name}"))
    [
      "kudo-session-list"
      "kudo-puppet-enter"
      "kudo-puppet-exit"
      "kudo-puppet-drive"
      "kudo-puppet-release"
    ];
in
{
  home.packages = [ agy-powerline ];

  home.file = builtins.listToAttrs
    (map
      (name: {
        name = ".gemini/config/skills/${name}";
        value = {
          source = flake.inputs.kudo + "/.claude/skills/${name}";
          recursive = true;
        };
      })
      kudoSkills) // {
    ".gemini/config/mcp_config.json" = {
      force = true;
      text = builtins.toJSON {
        mcpServers = kudoMcp;
      };
    };

    ".agy-powerline/statusline.config.json" = {
      force = true;
      source = ./agy-powerline.config.json;
    };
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
