{ config
, flake
, lib
, pkgs
, ...
}:
let
  # Codex owns ~/.codex/config.toml and the per-profile
  # ~/.codex/deepseek.config.toml: it writes project trust, model hints, and
  # hook trust hashes into them. So instead of making them read-only Nix
  # symlinks, home-manager merges managed fragments into the existing files on
  # activation, keeping whatever Codex and the user wrote.
  edgerRepos = [ "hub" "jig" "kinora" "kudo" "kura" "moco" "tsui" ];
  codexPkg = flake.inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.codex;
  kudoMcp = lib.optionalAttrs (lib.attrByPath [ "services" "kudo-node" "enable" ] false config) {
    kudo = {
      command = "${config.home.profileDirectory}/bin/kudo-mcp";
      args = [ ];
      env.KUDO_AGENT_HARNESS = "codex";
    };
  };

  managedConfig = {
    analytics.enabled = false;
    # kudo's Codex trust preflight refuses a puppet spawn whose cwd is not
    # trusted in config.toml; the puppet recipes spawn in these repos.
    projects = {
      "${config.home.homeDirectory}/agents/flakes".trust_level = "trusted";
      "${config.home.homeDirectory}/agents/hands".trust_level = "trusted";
      "${config.home.homeDirectory}/agents/irori".trust_level = "trusted";
    } // lib.listToAttrs (map
      (repo: lib.nameValuePair "${config.home.homeDirectory}/agents/edger/${repo}" {
        trust_level = "trusted";
      })
      edgerRepos);
    # Only kudo globally; external MCP servers live in ~/agents/hands and load
    # from its project-scoped .codex/config.toml only for sessions started there.
    mcp_servers = kudoMcp;
    # Built-in TUI status line (matches the work flakes setup). Animations stay
    # off because the streaming commit animation can duplicate a reply in
    # zellij on older Codex versions.
    tui = {
      status_line = [
        "model-with-reasoning"
        "context-used"
        "context-window-size"
        "used-tokens"
        "git-branch"
      ];
      animations = false;
    };
  };

  managedConfigJson = pkgs.writeText "codex-managed-config.json" (builtins.toJSON managedConfig);

  # tomli-w lets us rewrite the merged file losslessly enough for Codex (which
  # reads plain TOML); comments in the user's file are not preserved.
  python = pkgs.python3.withPackages (ps: [ ps.tomli-w ]);

  # Codex only knows the bundled OpenAI models; non-OpenAI model names decode
  # into fallback metadata unless they appear in a model catalog
  # (model_catalog_json). Build a catalog from the bundled one plus entries for
  # the DeepSeek and Bailian models, cloning a bundled entry as the metadata
  # template so prompts/feature flags track the installed Codex version.
  codexModelCatalog = pkgs.runCommand "codex-custom-model-catalog.json"
    {
      nativeBuildInputs = [ python ];
    } ''
    export HOME="$TMPDIR"
    export CODEX_HOME="$TMPDIR/codex-home"
    mkdir -p "$CODEX_HOME"
    ${codexPkg}/bin/codex debug models --bundled > bundled.json
    ${python}/bin/python3 -I ${catalogPy} bundled.json "$out"
  '';
  catalogPy = pkgs.writeText "codex-custom-model-catalog.py" ''
    import copy, json, sys

    bundled_path, out_path = sys.argv[1], sys.argv[2]
    catalog = json.load(open(bundled_path))
    models = catalog["models"]
    template = next((m for m in models if m["slug"] == "gpt-5.5"), models[0])

    def make_model(slug, display_name, description, input_modalities=None, provider_label="DeepSeek"):
        m = copy.deepcopy(template)
        m.update(
            slug=slug,
            display_name=display_name,
            description=description,
            context_window=1048576,
            max_context_window=1048576,
            auto_compact_token_limit=None,
            effective_context_window_percent=100,
            input_modalities=input_modalities or ["text"],
            priority=100,
            additional_speed_tiers=[],
            service_tiers=[],
            availability_nux=None,
            upgrade=None,
            default_reasoning_summary="auto",
            supported_reasoning_levels=[],
            apply_patch_tool_type=None,
            web_search_tool_type="text",
            supports_search_tool=False,
            supports_experimental_context=False,
            supports_reasoning_effort_updates=False,
            experimental_supported_tools=[],
            use_responses_lite=False,
            node_repl_auto_review_required=False,
            node_repl_disabled=False,
            tool_mode=None,
            multi_agent_version=None,
        )
        m.pop("default_reasoning_level", None)
        prompt = m.get("base_instructions", "").replace(
            "a coding agent based on GPT-5", f"a coding agent powered by {provider_label}"
        )
        m["base_instructions"] = prompt
        msgs = m.get("model_messages")
        if isinstance(msgs, dict) and "instructions_template" in msgs:
            msgs["instructions_template"] = msgs["instructions_template"].replace(
                "a coding agent based on GPT-5", f"a coding agent powered by {provider_label}"
            )
        return m

    models.extend([
        make_model("deepseek-flash", "DeepSeek Flash", "DeepSeek Flash via the DeepSeek API."),
        make_model("deepseek-v4-pro", "DeepSeek V4 Pro", "DeepSeek V4 Pro via DeepSeek / Bailian."),
        make_model(
            "deepseek-v4.1-flash",
            "DeepSeek V4.1 Flash",
            "DeepSeek V4.1 Flash via Bailian Token Plan.",
            input_modalities=["text", "image"],
        ),
        make_model(
            "qwen4-max",
            "Qwen4 Max",
            "Qwen4 Max via Bailian Token Plan.",
            input_modalities=["text", "image"],
            provider_label="Qwen",
        ),
    ])
    json.dump(catalog, open(out_path, "w"), separators=(",", ":"))
  '';

  # DeepSeek is mainly for cost control; pass -m deepseek-v4-pro for the pro model.
  # Yolo mode is the default: no approvals and no sandbox.
  deepseekManagedConfig = {
    analytics.enabled = false;
    model = "deepseek-flash";
    model_provider = "deepseek";
    model_catalog_json = "${codexModelCatalog}";
    # DeepSeek's 1M window, compact at 75% (same window as claude-deepseek).
    model_context_window = 1048576;
    model_auto_compact_token_limit = 786432;
    approval_policy = "never";
    sandbox_mode = "danger-full-access";
    mcp_servers = kudoMcp;
    model_providers.deepseek = {
      name = "DeepSeek";
      base_url = "https://api.deepseek.com";
      env_key = "DEEPSEEK_API_KEY";
      wire_api = "responses";
    };
  };

  deepseekConfigJson = pkgs.writeText "codex-deepseek-managed-config.json" (builtins.toJSON deepseekManagedConfig);

  # Bailian Token Plan via Bifrost OpenAI passthrough (Responses API).
  # Defaults to qwen4-max; pass -m deepseek-v4.1-flash or -m deepseek-v4-pro to switch.
  bailianManagedConfig = {
    analytics.enabled = false;
    model = "qwen4-max";
    model_provider = "bailian";
    model_catalog_json = "${codexModelCatalog}";
    # 1M window, compact at 75% (matching deepseekManagedConfig and claude-bailian).
    model_context_window = 1048576;
    model_auto_compact_token_limit = 786432;
    approval_policy = "never";
    sandbox_mode = "danger-full-access";
    mcp_servers = kudoMcp;
    model_providers.bailian = {
      name = "Bailian Token Plan";
      base_url = "http://10.100.0.4:8080/openai_passthrough/v1";
      env_key = "BIFROST_LLM_VK";
      wire_api = "responses";
      http_headers."x-model-provider" = "bailian";
    };
  };

  bailianConfigJson = pkgs.writeText "codex-bailian-managed-config.json" (builtins.toJSON bailianManagedConfig);

  # `codex app-server` rejects --profile, so the profile launchers run it with
  # their settings as -c overrides instead.
  renderConfigOverrides =
    let
      render = prefix: value:
        if builtins.isAttrs value then
          lib.concatLists
            (lib.mapAttrsToList
              (key: val: render (if prefix == "" then key else "${prefix}.${key}") val)
              value)
        else
          [ "-c" "${prefix}=${builtins.toJSON value}" ];
    in
    render "";

  codexDeepseekAppServer = pkgs.writeShellScriptBin "codex-deepseek-app-server" ''
    exec codex ${lib.escapeShellArgs (renderConfigOverrides deepseekManagedConfig)} app-server "$@"
  '';

  codexBailianAppServer = pkgs.writeShellScriptBin "codex-bailian-app-server" ''
    exec codex ${lib.escapeShellArgs (renderConfigOverrides bailianManagedConfig)} app-server "$@"
  '';

  mergeScript = pkgs.writeShellScript "codex-config-merge" ''
    exec ${python}/bin/python3 -I ${mergePy} "$@"
  '';
  mergePy = pkgs.writeText "codex-config-merge.py" ''
    import json, os, pathlib, sys, tempfile, tomllib, tomli_w

    config_path = pathlib.Path(sys.argv[1])
    managed_path = pathlib.Path(sys.argv[2])
    managed = json.loads(managed_path.read_text())

    existing = {}
    if config_path.exists():
        text = config_path.read_text()
        if text.strip():
            try:
                existing = tomllib.loads(text)
            except tomllib.TOMLDecodeError as exc:
                sys.exit(f"codex-config-merge: cannot parse {config_path}: {exc}")

    def merge(dst, src):
        for key, value in src.items():
            if key == "mcp_servers":
                dst[key] = value
            elif isinstance(value, dict) and isinstance(dst.get(key), dict):
                merge(dst[key], value)
            else:
                dst[key] = value
        return dst

    merge(existing, managed)
    rendered = tomli_w.dumps(existing)
    old = config_path.read_text() if config_path.exists() else ""
    if old == rendered and not config_path.is_symlink():
        raise SystemExit(0)

    config_path.parent.mkdir(parents=True, exist_ok=True)
    # Replace read-only symlinks (old Nix-managed files) with writable regular files.
    if config_path.is_symlink() or not config_path.exists():
        mode = 0o600
    else:
        mode = config_path.stat().st_mode & 0o777
        if not (mode & 0o200):
            mode = 0o600
    fd, tmp = tempfile.mkstemp(prefix=".config.toml.", dir=config_path.parent)
    try:
        with os.fdopen(fd, "w") as fh:
            fh.write(rendered)
        os.chmod(tmp, mode)
        os.replace(tmp, config_path)
    except BaseException:
        try:
            os.unlink(tmp)
        except FileNotFoundError:
            pass
        raise
  '';
in
{
  home.packages = [ codexDeepseekAppServer codexBailianAppServer ];

  home.activation.codexConfigMerge = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${mergeScript} "${config.home.homeDirectory}/.codex/config.toml" "${managedConfigJson}"
    run ${mergeScript} "${config.home.homeDirectory}/.codex/deepseek.config.toml" "${deepseekConfigJson}"
    run ${mergeScript} "${config.home.homeDirectory}/.codex/bailian.config.toml" "${bailianConfigJson}"
  '';
}
