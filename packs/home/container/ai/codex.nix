{ config
, flake
, lib
, pkgs
, ...
}:
let
  # Codex owns ~/.codex/config.toml: it writes project trust there
  # (`[projects."<cwd>"] trust_level = "trusted"`) and hook trust hashes. So
  # instead of making it a read-only Nix symlink, home-manager merges this
  # managed fragment into the existing file on activation, keeping whatever
  # Codex and the user wrote.
  kudoMcp = lib.optionalAttrs (lib.attrByPath [ "services" "kudo-node" "enable" ] false config) {
    kudo = {
      command = "${config.home.profileDirectory}/bin/kudo-mcp";
      args = [ ];
      env.KUDO_AGENT_HARNESS = "codex";
    };
  };

  managedConfig = {
    # kudo's Codex trust preflight refuses a puppet spawn whose cwd is not
    # trusted in config.toml; the puppet recipes spawn in these repos.
    projects = {
      "${config.home.homeDirectory}/agents/flakes".trust_level = "trusted";
      "${config.home.homeDirectory}/agents/edger/kudo".trust_level = "trusted";
      "${config.home.homeDirectory}/agents/hands".trust_level = "trusted";
      "${config.home.homeDirectory}/agents/irori".trust_level = "trusted";
    };
    # Only kudo globally; external MCP servers live in ~/agents/hands and load
    # from its project-scoped .codex/config.toml only for sessions started there.
    mcp_servers = kudoMcp;
  };

  managedConfigJson = pkgs.writeText "codex-managed-config.json" (builtins.toJSON managedConfig);

  # tomli-w lets us rewrite the merged file losslessly enough for Codex (which
  # reads plain TOML); comments in the user's file are not preserved.
  python = pkgs.python3.withPackages (ps: [ ps.tomli-w ]);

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
            if isinstance(value, dict) and isinstance(dst.get(key), dict):
                merge(dst[key], value)
            else:
                dst[key] = value
        return dst

    merge(existing, managed)
    rendered = tomli_w.dumps(existing)
    old = config_path.read_text() if config_path.exists() else ""
    if old == rendered:
        raise SystemExit(0)

    config_path.parent.mkdir(parents=True, exist_ok=True)
    mode = (config_path.stat().st_mode & 0o777) if config_path.exists() else 0o600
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
  home.file.".codex/deepseek.config.toml".text = ''
    # DeepSeek is mainly for cost control; pass -m deepseek-v4-pro for the pro model.
    model = "deepseek-flash"
    model_provider = "deepseek"
    # DeepSeek's 1M window, compact at 75% (same window as claude-deepseek).
    model_context_window = 1048576
    model_auto_compact_token_limit = 786432

    [model_providers.deepseek]
    name = "DeepSeek"
    base_url = "https://api.deepseek.com"
    env_key = "DEEPSEEK_API_KEY"
    wire_api = "responses"
  '';

  home.activation.codexConfigMerge = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${mergeScript} "${config.home.homeDirectory}/.codex/config.toml" "${managedConfigJson}"
  '';
}
