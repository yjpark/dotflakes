{ config
, flake
, lib
, pkgs
, ...
}:
let
  dsh = flake.inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.dsh;
  kudoShim = "${config.services.kudo-node.package}/bin/kudo-shim";
  kudoMcp = "${config.kudoMcp.wrapper}/bin/kudo-mcp";

  puppetPatch = pkgs.writeText "dsh-kudo-puppet.yml" ''
    - insert:
        - id: kudo-mcp
          name: '@deepseek-ai/dsh-mcp-client'
          config:
            serverName: kudo
            transport: stdio
            command: ${kudoMcp}
            args: []
            env:
              KUDO_SESSION_ID: !!js process.env.KUDO_SESSION_ID
              KUDO_AGENT_HARNESS: dsh
            cwd: !!js process.cwd()
            failOnStartupError: true
  '';

  webPatch = pkgs.writeText "dsh-kudo-web.yml" ''
    - insert:
        - id: kudo-mcp
          name: '@deepseek-ai/dsh-mcp-client'
          config:
            serverName: kudo
            transport: stdio
            command: ${kudoMcp}
            args: []
            env:
              KUDO_AGENT_HARNESS: dsh
            cwd: !!js process.cwd()
            failOnStartupError: true
  '';

  bailianProviderPatch = pkgs.writeText "dsh-bailian-provider.yml" ''
    - insert:
        - id: llm-pi-ai-bailian
          name: '@deepseek-ai/dsh-llm-pi-ai/provider'
          config:
            provider: qwen-token-plan-individual-cn
            displayName: Bailian Token Plan
            apiKeyEnv: BIFROST_LLM_VK
            baseURL: http://10.100.0.4:8080/openai_passthrough/v1
            headers:
              x-model-provider: bailian
            models:
              - id: deepseek-v4.1-flash
              - id: qwen4-max
              - id: deepseek-v4-pro
  '';

  bailianDefaultPatch = pkgs.writeText "dsh-bailian-default.yml" ''
    - id: agent-default-model
      config:
        provider: qwen-token-plan-individual-cn
        model: deepseek-v4.1-flash
  '';

  dshBailian = pkgs.writeShellScriptBin "dsh-bailian" ''
    if [[ -z "''${BIFROST_LLM_VK:-}" && -r "$HOME/.config/bifrost/llm-vk.env" ]]; then
      set -a
      . "$HOME/.config/bifrost/llm-vk.env"
      set +a
    fi
    if [[ "$#" -eq 0 ]]; then
      exec ${dsh}/bin/dsh web \
        --patch ${bailianProviderPatch} \
        --patch ${bailianDefaultPatch}
    fi
    case "$1" in
      plugin|-h|--help|-V|--version)
        exec ${dsh}/bin/dsh "$@"
        ;;
      --profile)
        if [[ "$#" -lt 2 ]]; then
          exec ${dsh}/bin/dsh "$@"
        fi
        profile="$2"
        shift 2
        exec ${dsh}/bin/dsh --profile "$profile" \
          --patch ${bailianProviderPatch} \
          --patch ${bailianDefaultPatch} \
          "$@"
        ;;
      -*)
        exec ${dsh}/bin/dsh \
          --patch ${bailianProviderPatch} \
          --patch ${bailianDefaultPatch} \
          "$@"
        ;;
      *)
        profile="$1"
        shift
        exec ${dsh}/bin/dsh "$profile" \
          --patch ${bailianProviderPatch} \
          --patch ${bailianDefaultPatch} \
          "$@"
        ;;
    esac
  '';

  dshDeepseek = pkgs.writeShellScriptBin "dsh-deepseek" ''
    if [[ -z "''${HTTPS_PROXY:-}" && -r /etc/onecli-proxy-auth ]]; then
      . /etc/onecli-proxy-auth
      export HTTPS_PROXY HTTP_PROXY
    fi
    export DEEPSEEK_API_KEY="onecli-managed"
    if [[ "$#" -eq 0 ]]; then
      set -- web
    fi
    exec ${dsh}/bin/dsh "$@"
  '';

  dshWebUrl = pkgs.writeShellScriptBin "dsh-web-url" ''
    host="''${1:-edger}"
    if [[ "$host" != "edger" && "$host" != "pc" ]]; then
      printf 'usage: dsh-web-url [edger|pc]\n' >&2
      exit 2
    fi
    entry="$(${pkgs.systemd}/bin/journalctl --user-unit dsh-web.service --grep '^dsh web: https://' -n 1 --no-pager --output=cat)"
    if [[ "$entry" != "dsh web: "* ]]; then
      printf 'dsh-web has not published a launch URL\n' >&2
      exit 1
    fi
    url="''${entry#dsh web: }"
    printf '%s\n' "''${url/dsh.edger.yjpark.org/dsh.$host.yjpark.org}"
  '';

  dshPuppet = pkgs.writeShellScriptBin "dsh-puppet" ''
    if [[ -z "''${BIFROST_LLM_VK:-}" && -r "$HOME/.config/bifrost/llm-vk.env" ]]; then
      set -a
      . "$HOME/.config/bifrost/llm-vk.env"
      set +a
    fi
    if [[ -z "''${BIFROST_LLM_VK:-}" ]]; then
      printf 'dsh-puppet: missing BIFROST_LLM_VK (and ~/.config/bifrost/llm-vk.env not readable)\n' >&2
      exit 1
    fi
    export DSH_PERMISSION_MODE="danger-full-access"
    export DSH_PUPPET_DSH="${dshBailian}/bin/dsh-bailian"
    export DSH_PUPPET_PATCH="${puppetPatch}"
    export DSH_PUPPET_KUDO_SHIM="${kudoShim}"
    export DSH_PUPPET_KUDO_MCP="${kudoMcp}"
    exec ${pkgs.python3}/bin/python3 -I ${./dsh-puppet.py}
  '';
in
{
  home.packages = [ dshBailian dshDeepseek dshPuppet dshWebUrl ];

  systemd.user.services.dsh-web = {
    Unit.Description = "DeepSeek Harness Web UI";
    Service = {
      ExecStart = lib.concatStringsSep " " [
        "${dshDeepseek}/bin/dsh-deepseek"
        "--profile web"
        "--patch ${webPatch}"
        "--patch ${bailianProviderPatch}"
        "--no-open"
        "--host 10.100.0.100"
        "--port 3080"
        "--public-url https://dsh.edger.yjpark.org/"
        "--trusted-host dsh.edger.yjpark.org dsh.pc.yjpark.org yolo-3080.edger.yjpark.org yolo-3080.pc.yjpark.org 3080.yolo.incus"
      ];
      EnvironmentFile = [
        "-${config.home.homeDirectory}/.config/bifrost/llm-vk.env"
      ];
      Environment = [
        "NODE_EXTRA_CA_CERTS=/var/lib/onecli/ca.crt"
        "NODE_USE_ENV_PROXY=1"
      ];
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = [ "default.target" ];
  };

  home.file.".dsh/skills/kudo-puppet-enter/SKILL.md".text = ''
    ---
    name: kudo-puppet-enter
    description: Handle one Kudo puppet mailbox message in a DSH session whose external launcher owns registration, target mode, and mailbox wakes.
    ---

    # kudo-puppet-enter (DSH variant)

    Read `upstream.md` next to this file for the complete HELLO, prompt, reply,
    and QUIT protocol. Apply its **On each wake** and **Rules** sections to the
    one rendered mailbox message in the current prompt.

    The external `dsh-puppet` launcher has already enabled target mode, printed
    the pairing code, and delivered this message through `wait-message`. Skip
    upstream **Start** and **The wake**: do not run `puppet enable`, `puppet
    hook`, or `wait-message`, and do not arm a background waiter. The launcher
    resumes this same DSH conversation when the next message arrives.

    The harness is `dsh`, and `KUDO_SESSION_ID` identifies this target. Use the
    Kudo MCP tools for `session_send`; use `kudo-shim puppet state` and
    `kudo-shim puppet disable` for target state transitions. End the turn after
    handling the message so control returns to the launcher.
  '';

  home.file.".dsh/skills/kudo-puppet-enter/upstream.md".source =
    flake.inputs.kudo + "/.claude/skills/kudo-puppet-enter/SKILL.md";
}
