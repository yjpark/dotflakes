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

  # Mirror container-wide NO_PROXY list from packs/nixos/container/onecli-proxy.nix
  # so user services (which do not inherit profile.d or full login env) bypass
  # OneCLI for local/direct hosts.
  noProxy = lib.concatStringsSep "," [
    "localhost"
    "127.0.0.1"
    "::1"
    # Bifrost MCP gateway on the incus bridge (direct HTTP, never via OneCLI).
    "10.100.0.4"
    "anthropic.com"
    ".anthropic.com"
    "claude.ai"
    ".claude.ai"
    "claude.com"
    ".claude.com"
    # The kimi CLI keeps its subscription OAuth login on the agent, and OneCLI
    # refuses hosts it holds no credential for, so this container-wide list
    # keeps every kimi host direct.
    "kimi.com"
    ".kimi.com"
    # Antigravity also keeps its subscription login on the agent. Its Google
    # OAuth and model traffic use the direct egress path through host clash.
    "accounts.google.com"
    "googleapis.com"
    ".googleapis.com"
  ];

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

  # Default the Web UI "Work details" conversation mode to Standard. The
  # dsh-web-app `ui-chat` Host row owns `transcriptView` (compact/standard/
  # detailed/verbose); non-Desktop web clients default to `detailed`.
  # As with `bailianDefaultPatch`, this --patch overlay outranks the profile
  # patch that the Settings UI writes to, so Settings cannot change `ui-chat`
  # while the overlay is active.
  chatViewPatch = pkgs.writeText "dsh-chat-view.yml" ''
    - id: ui-chat
      name: '@deepseek-ai/dsh-client-ui-chat'
      config:
        transcriptView: standard
  '';

  handsPatch = "${config.home.homeDirectory}/agents/hands/.dsh/hands-web.patch.yml";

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
    webPatches=()
    case "''${1:-}" in
      ""|web) webPatches=(--patch ${chatViewPatch}) ;;
      --profile)
        if [[ "''${2:-}" == "web" ]]; then
          webPatches=(--patch ${chatViewPatch})
        fi
        ;;
    esac
    if [[ "$#" -eq 0 ]]; then
      exec ${dsh}/bin/dsh web \
        --patch ${bailianProviderPatch} \
        --patch ${bailianDefaultPatch} \
        "''${webPatches[@]}"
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
          "''${webPatches[@]}" \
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
          "''${webPatches[@]}" \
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

  dshWebUrls = pkgs.writeShellScriptBin "dsh-web-urls" ''
    if [[ -n "''${1:-}" ]]; then
      host="$1"
    else
      host="$(tr -d "[:space:]" < /etc/incus-hostname 2>/dev/null)"
      host="''${host:-edger}"
    fi
    if [[ "$host" != "edger" && "$host" != "pc" ]]; then
      printf 'usage: dsh-web-urls [edger|pc]\n' >&2
      exit 2
    fi
    for unit in dsh-web.service dsh-web-hands.service; do
      if [[ "$unit" == "dsh-web-hands.service" && ! -e "${handsPatch}" ]]; then
        printf '%s: disabled (missing %s)\n' "$unit" "${handsPatch}"
        continue
      fi
      entry="$(${pkgs.systemd}/bin/journalctl --user-unit "$unit" --grep '^dsh web: https://' -n 1 --no-pager --output=cat)"
      if [[ "$entry" != "dsh web: "* ]]; then
        printf '%s has not published a launch URL\n' "$unit" >&2
        exit 1
      fi
      url="''${entry#dsh web: }"
      url="$(printf '%s' "$url" | ${pkgs.gnused}/bin/sed -E "s#https://(dsh|hands)\.(edger|pc)\.yjpark\.org#https://\1.$host.yjpark.org#g")"
      printf '%s: %s\n' "$unit" "$url"
    done
  '';

  dshWebStart = pkgs.writeShellScript "dsh-web-start" ''
    read_host() {
      local h
      h="$(tr -d "[:space:]" < /etc/incus-hostname 2>/dev/null)"
      printf '%s' "''${h:-edger}"
    }
    host="$(read_host)"
    exec ${dshDeepseek}/bin/dsh-deepseek \
      --profile web \
      --patch ${webPatch} \
      --patch ${bailianProviderPatch} \
      --patch ${chatViewPatch} \
      --no-open \
      --host 10.100.0.100 \
      --port 3080 \
      --public-url "https://dsh.$host.yjpark.org/" \
      --trusted-host \
        dsh.edger.yjpark.org \
        dsh.pc.yjpark.org \
        yolo-3080.edger.yjpark.org \
        yolo-3080.pc.yjpark.org \
        3080.yolo.incus
  '';

  dshWebHandsStart = pkgs.writeShellScript "dsh-web-hands-start" ''
    read_host() {
      local h
      h="$(tr -d "[:space:]" < /etc/incus-hostname 2>/dev/null)"
      printf '%s' "''${h:-edger}"
    }
    host="$(read_host)"
    exec ${dshDeepseek}/bin/dsh-deepseek \
      --profile web \
      --patch ${webPatch} \
      --patch ${handsPatch} \
      --patch ${bailianProviderPatch} \
      --patch ${chatViewPatch} \
      --no-open \
      --host 10.100.0.100 \
      --port 3081 \
      --public-url "https://hands.$host.yjpark.org/" \
      --trusted-host \
        hands.edger.yjpark.org \
        hands.pc.yjpark.org \
        yolo-3081.edger.yjpark.org \
        yolo-3081.pc.yjpark.org \
        3081.yolo.incus
  '';

  dshPuppet = pkgs.writeShellScriptBin "dsh-puppet" ''
    export DSH_PUPPET_KUDO_SHIM="${kudoShim}"
    export DSH_PUPPET_KUDO_MCP="${kudoMcp}"
    export DSH_PUPPET_WEB_URL="http://10.100.0.100:3080"
    export DSH_PUPPET_PROVIDER="qwen-token-plan-individual-cn"
    export DSH_PUPPET_MODEL="deepseek-v4.1-flash"
    export DSH_PUPPET_PERMISSION_PRESET="danger-full-access"
    export DSH_PUPPET_JOURNALCTL="${pkgs.systemd}/bin/journalctl"
    exec ${pkgs.python3}/bin/python3 -I ${./dsh-puppet.py}
  '';
in
{
  home.packages = [ dshBailian dshDeepseek dshPuppet dshWebUrls ];

  systemd.user.services.dsh-web = {
    Unit.Description = "DeepSeek Harness Web UI";
    Service = {
      ExecStart = "${dshWebStart}";
      EnvironmentFile = [
        "-${config.home.homeDirectory}/.config/bifrost/llm-vk.env"
      ];
      Environment = [
        "NODE_EXTRA_CA_CERTS=/var/lib/onecli/ca.crt"
        "NODE_USE_ENV_PROXY=1"
        "SSL_CERT_FILE=/var/lib/ingress/ca-bundle.crt"
        "GIT_SSL_CAINFO=/var/lib/ingress/ca-bundle.crt"
        "CARGO_HTTP_CAINFO=/var/lib/ingress/ca-bundle.crt"
        "NO_PROXY=${noProxy}"
        "no_proxy=${noProxy}"
      ];
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = [ "default.target" ];
  };

  systemd.user.services.dsh-web-hands = {
    Unit.Description = "DeepSeek Harness Web UI for hands";
    Unit.ConditionPathExists = handsPatch;
    Service = {
      ExecStart = "${dshWebHandsStart}";
      EnvironmentFile = [
        "-${config.home.homeDirectory}/.config/bifrost/llm-vk.env"
      ];
      Environment = [
        "DSH_HOME=%h/.local/share/dsh-hands"
        "NODE_EXTRA_CA_CERTS=/var/lib/onecli/ca.crt"
        "NODE_USE_ENV_PROXY=1"
        "SSL_CERT_FILE=/var/lib/ingress/ca-bundle.crt"
        "GIT_SSL_CAINFO=/var/lib/ingress/ca-bundle.crt"
        "CARGO_HTTP_CAINFO=/var/lib/ingress/ca-bundle.crt"
        "NO_PROXY=${noProxy}"
        "no_proxy=${noProxy}"
        "PATH=${config.home.profileDirectory}/bin:/run/current-system/sw/bin:/usr/bin:/bin"
      ];
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = [ "default.target" ];
  };
}
