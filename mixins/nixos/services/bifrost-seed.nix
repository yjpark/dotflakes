# Seed Bifrost's config.json (admin auth, virtual keys, LLM providers, Gmail MCP
# client) and hand the virtual keys to local harnesses.
#
# Secrets live in secrets/bifrost.yaml. The host decrypts them into sops
# templates and pushes the rendered config.json into the bifrost container;
# the container's podman-bifrost service is restarted only when the config
# changes. Virtual keys are also installed for the host user and pushed into
# yolo:
#   ~/.config/bifrost/vk.env      — hands VK (Gmail MCP; read by bifrost-mcp)
#   ~/.config/bifrost/llm-vk.env  — llm VK (LLM inference; read by dsh-bailian / dsh-web)
{ config, pkgs, ... }:
let
  host = config.networking.hostName;
  incus = "${config.virtualisation.incus.package}/bin/incus";

  secret = key: {
    sopsFile = ./secrets/bifrost.yaml;
    key = key;
  };

  gitEdgerRoutes = [
    {
      id = "11111111-1111-4111-8111-111111111101";
      method = "GET";
      path = "/*/info/refs";
      stream = true;
      billable = false;
    }
    {
      id = "11111111-1111-4111-8111-111111111102";
      method = "POST";
      path = "/*/git-upload-pack";
      stream = true;
      billable = false;
    }
    {
      id = "11111111-1111-4111-8111-111111111103";
      method = "POST";
      path = "/*/git-receive-pack";
      stream = true;
      billable = false;
    }
  ];

  gitYjparkRoutes = [
    {
      id = "22222222-2222-4222-8222-222222222201";
      method = "GET";
      path = "/*/info/refs";
      stream = true;
      billable = false;
    }
    {
      id = "22222222-2222-4222-8222-222222222202";
      method = "POST";
      path = "/*/git-upload-pack";
      stream = true;
      billable = false;
    }
    {
      id = "22222222-2222-4222-8222-222222222203";
      method = "POST";
      path = "/*/git-receive-pack";
      stream = true;
      billable = false;
    }
  ];

  gitRelayGrants = [
    {
      relay_name = "git-edger";
      routes = map (r: r.id) gitEdgerRoutes;
    }
    {
      relay_name = "git-yjpark";
      routes = map (r: r.id) gitYjparkRoutes;
    }
  ];

  bailianProviderConfigs = [
    {
      provider = "bailian";
      weight = 1.0;
      allowed_models = [
        "qwen4-max"
        "deepseek-v4-pro"
        "deepseek-v4.1-flash"
      ];
      key_ids = [ "*" ];
    }
    {
      provider = "bailian-anthropic";
      weight = 1.0;
      allowed_models = [
        "qwen4-max"
        "deepseek-v4-pro"
        "deepseek-v4.1-flash"
      ];
      key_ids = [ "*" ];
    }
  ];

  githubMcpGrants = [
    {
      mcp_client_name = "github_edger";
      tools_to_execute = [ "*" ];
    }
    {
      mcp_client_name = "github_yjpark";
      tools_to_execute = [ "*" ];
    }
  ];

  bifrostConfig = {
    "$schema" = "https://www.getbifrost.ai/schema";
    source_of_truth = "config.json";
    encryption_key = config.sops.placeholder."bifrost/encryption_key";
    setup_token = config.sops.placeholder."bifrost/setup_token";
    client = {
      mcp_external_client_url = "https://bifrost.${host}.yjpark.org";
      mcp_server_auth_mode = "headers";
      enforce_auth_on_inference = true;
    };
    providers = {
      bailian = {
        keys = [
          {
            name = "bailian-token-plan";
            value = config.sops.placeholder."bifrost/bailian_api_key";
            models = [
              "qwen4-max"
              "deepseek-v4-pro"
              "deepseek-v4.1-flash"
            ];
            weight = 1.0;
          }
        ];
        network_config = {
          base_url = "https://token-plan.cn-beijing.maas.aliyuncs.com/compatible-mode";
        };
        custom_provider_config = {
          base_provider_type = "openai";
          allowed_requests = {
            list_models = true;
            chat_completion = true;
            chat_completion_stream = true;
            passthrough = true;
            passthrough_stream = true;
          };
        };
        passthrough = {
          allowed_routes = [
            { path = "/v1/**"; }
          ];
        };
      };
      "bailian-anthropic" = {
        keys = [
          {
            name = "bailian-token-plan";
            value = config.sops.placeholder."bifrost/bailian_api_key";
            models = [
              "qwen4-max"
              "deepseek-v4-pro"
              "deepseek-v4.1-flash"
            ];
            weight = 1.0;
          }
        ];
        network_config = {
          base_url = "https://token-plan.cn-beijing.maas.aliyuncs.com/apps/anthropic";
        };
        custom_provider_config = {
          base_provider_type = "anthropic";
          allowed_requests = {
            list_models = true;
            chat_completion = true;
            chat_completion_stream = true;
            count_tokens = true;
            passthrough = true;
            passthrough_stream = true;
          };
        };
        passthrough = {
          allowed_routes = [
            { path = "/v1/**"; }
          ];
        };
      };
    };
    relays = [
      {
        name = "git-edger";
        description = "Git smart-HTTP relay for github.com/edger-dev";
        base_url = "https://github.com/edger-dev";
        auth = {
          type = "basic";
        };
        credential = {
          value = "x-access-token:${config.sops.placeholder."bifrost/github_pat_edger"}";
        };
        routes = gitEdgerRoutes;
      }
      {
        name = "git-yjpark";
        description = "Git smart-HTTP relay for github.com/yjpark";
        base_url = "https://github.com/yjpark";
        auth = {
          type = "basic";
        };
        credential = {
          value = "x-access-token:${config.sops.placeholder."bifrost/github_pat_yjpark"}";
        };
        routes = gitYjparkRoutes;
      }
    ];
    governance = {
      auth_config = {
        admin_username = config.sops.placeholder."bifrost/admin_username";
        admin_password = config.sops.placeholder."bifrost/admin_password";
        is_enabled = true;
      };
      virtual_keys = [
        {
          id = "hands";
          name = "hands";
          description = "hands puppets and yolo GitHub/git access";
          value = config.sops.placeholder."bifrost/hands_virtual_key";
          is_active = true;
          mcp_configs = [
            {
              mcp_client_name = "gmail";
              tools_to_execute = [ "*" ];
            }
          ] ++ githubMcpGrants;
          relay_configs = gitRelayGrants;
        }
        {
          id = "llm";
          name = "llm";
          description = "LLM inference (Bailian Token Plan)";
          value = config.sops.placeholder."bifrost/llm_virtual_key";
          is_active = true;
          provider_configs = bailianProviderConfigs;
        }
        {
          id = "p2";
          name = "p2";
          description = "p2 host (LLM inference + GitHub MCP + git relays; no Gmail)";
          value = config.sops.placeholder."bifrost/p2_virtual_key";
          is_active = true;
          provider_configs = bailianProviderConfigs;
          mcp_configs = githubMcpGrants;
          relay_configs = gitRelayGrants;
        }
      ];
    };
    mcp = {
      client_configs = [
        {
          name = "gmail";
          description = "Gmail (v1self): mail, drafts, labels and filters";
          connection_type = "http";
          connection_string = "https://gmailmcp.googleapis.com/mcp/v1self";
          auth_type = "oauth";
          oauth_config = {
            client_id = config.sops.placeholder."bifrost/google_oauth_client_id";
            client_secret = config.sops.placeholder."bifrost/google_oauth_client_secret";
            authorize_url = "https://accounts.google.com/o/oauth2/v2/auth?access_type=offline&prompt=consent";
            token_url = "https://oauth2.googleapis.com/token";
            scopes = [
              "https://www.googleapis.com/auth/gmail.readonly"
              "https://www.googleapis.com/auth/gmail.compose"
              "https://www.googleapis.com/auth/gmail.modify"
              "https://www.googleapis.com/auth/gmail.settings.basic"
            ];
            resource = "https://gmailmcp.googleapis.com/mcp/v1self";
          };
          tools_to_execute = [ "*" ];
        }
        {
          name = "github_edger";
          description = "GitHub MCP (edger-dev repositories)";
          connection_type = "http";
          connection_string = "https://api.githubcopilot.com/mcp/";
          auth_type = "headers";
          headers = {
            Authorization = "Bearer ${config.sops.placeholder."bifrost/github_pat_edger"}";
          };
          tools_to_execute = [ "*" ];
        }
        {
          name = "github_yjpark";
          description = "GitHub MCP (yjpark repositories)";
          connection_type = "http";
          connection_string = "https://api.githubcopilot.com/mcp/";
          auth_type = "headers";
          headers = {
            Authorization = "Bearer ${config.sops.placeholder."bifrost/github_pat_yjpark"}";
          };
          tools_to_execute = [ "*" ];
        }
      ];
    };
  };

  verifyScript = pkgs.writeText "bifrost-verify-mcp.py" ''
    #!/usr/bin/env python3
    """Complete Bifrost's admin OAuth verification for an MCP client.

    Starts initiate-verification, prints the Google authorize URL, polls the
    status endpoint, and completes the OAuth flow once the browser consent
    returns. Admin credentials come from BIFROST_ADMIN_USERNAME /
    BIFROST_ADMIN_PASSWORD or ~/.config/bifrost/admin.env.
    """

    import base64
    import json
    import os
    import sys
    import time
    import urllib.error
    import urllib.request


    def load_env_file(path):
        out = {}
        try:
            with open(path, "r", encoding="utf-8") as fh:
                for line in fh:
                    line = line.strip()
                    if not line or line.startswith("#"):
                        continue
                    if line.startswith("export "):
                        line = line[7:].strip()
                    key, sep, value = line.partition("=")
                    if sep:
                        out[key.strip()] = value.strip().strip('"').strip("'")
        except FileNotFoundError:
            pass
        return out


    def fail(message):
        sys.stderr.write(f"bifrost-verify-mcp: {message}\n")
        sys.exit(1)


    def main():
        client_name = sys.argv[1] if len(sys.argv) > 1 else "gmail"
        file_env = load_env_file(os.path.expanduser("~/.config/bifrost/admin.env"))
        username = os.environ.get("BIFROST_ADMIN_USERNAME") or file_env.get("BIFROST_ADMIN_USERNAME")
        password = os.environ.get("BIFROST_ADMIN_PASSWORD") or file_env.get("BIFROST_ADMIN_PASSWORD")
        if not username or not password:
            fail("missing admin credentials (set BIFROST_ADMIN_USERNAME/BIFROST_ADMIN_PASSWORD or ~/.config/bifrost/admin.env)")

        base = os.environ.get("BIFROST_URL", "http://10.100.0.4:8080").rstrip("/")
        auth = "Bearer " + base64.b64encode(f"{username}:{password}".encode()).decode()
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))

        def request(method, path, payload=None, ok=(200, 202, 204)):
            url = base + path if path.startswith("/") else path
            data = None
            headers = {"Authorization": auth, "Accept": "application/json"}
            if payload is not None:
                data = json.dumps(payload).encode("utf-8")
                headers["Content-Type"] = "application/json"
            req = urllib.request.Request(url, data=data, headers=headers, method=method)
            try:
                with opener.open(req, timeout=60) as resp:
                    body = resp.read().decode("utf-8") or "{}"
                    if resp.status not in ok:
                        fail(f"{method} {path}: HTTP {resp.status}: {body[:300]}")
                    try:
                        return json.loads(body)
                    except ValueError:
                        return {}
            except urllib.error.HTTPError as exc:
                body = exc.read().decode("utf-8", "replace")
                fail(f"{method} {path}: HTTP {exc.code}: {body[:500]}")
            except urllib.error.URLError as exc:
                fail(f"{method} {path}: {exc}")

        listing = request("GET", "/api/mcp/clients")
        client = next(
            (row for row in listing.get("clients", [])
             if (row.get("config") or {}).get("name") == client_name),
            None,
        )
        if client is None:
            fail(f"MCP client {client_name!r} not found in Bifrost")

        config = client.get("config") or {}
        client_id = config.get("client_id") or config.get("id")
        state = client.get("state") or ""
        tools = client.get("tools") or []
        if not client_id:
            fail(f"MCP client {client_name!r} has no id")
        if state == "healthy" and tools:
            print(f"{client_name}: healthy ({len(tools)} tools)")
            return

        if state == "needs_reauth":
            pending = request("POST", f"/api/mcp/client/{client_id}/reauthorize", {})
        else:
            pending = request("POST", f"/api/mcp/client/{client_id}/initiate-verification", {})

        authorize_url = pending.get("authorize_url")
        status_url = pending.get("status_url")
        complete_url = pending.get("complete_url")
        if not authorize_url or not status_url or not complete_url:
            fail(f"unexpected verification response: {json.dumps(pending)[:500]}")

        print("Open this URL in a browser to authorize the MCP client:")
        print(authorize_url, flush=True)

        timeout = float(os.environ.get("BIFROST_VERIFY_TIMEOUT", "900"))
        deadline = time.time() + timeout
        while time.time() < deadline:
            status = request("GET", status_url).get("status")
            if status == "authorized":
                break
            if status in ("failed", "error", "expired", "revoked"):
                fail(f"OAuth status became {status!r}")
            time.sleep(2)
        else:
            fail("timed out waiting for browser authorization")

        last_error = None
        for _ in range(10):
            try:
                url = base + complete_url if complete_url.startswith("/") else complete_url
                req = urllib.request.Request(
                    url,
                    data=b"{}",
                    headers={"Authorization": auth, "Content-Type": "application/json", "Accept": "application/json"},
                    method="POST",
                )
                with opener.open(req, timeout=120) as resp:
                    body = resp.read().decode("utf-8") or "{}"
                    print(f"{client_name}: {body[:500]}")
                    break
            except urllib.error.HTTPError as exc:
                body = exc.read().decode("utf-8", "replace")
                last_error = f"HTTP {exc.code}: {body[:500]}"
                if exc.code == 409:
                    time.sleep(2)
                    continue
                fail(last_error)
            except urllib.error.URLError as exc:
                last_error = str(exc)
                time.sleep(2)
        else:
            fail(f"complete-oauth failed: {last_error}")

        listing = request("GET", "/api/mcp/clients")
        client = next(
            (row for row in listing.get("clients", [])
             if (row.get("config") or {}).get("name") == client_name),
            None,
        )
        if client is not None:
            tools = client.get("tools") or []
            print(f"{client_name}: state={client.get('state')} tools={len(tools)}")


    if __name__ == "__main__":
        main()
  '';

  bifrostVerify = pkgs.writeShellApplication {
    name = "bifrost-verify-mcp";
    runtimeInputs = [ pkgs.python3 ];
    text = ''
      exec ${pkgs.python3}/bin/python3 -I ${verifyScript} "$@"
    '';
  };

  pushYoloVk = pkgs.writeShellApplication {
    name = "bifrost-push-yolo-vk";
    runtimeInputs = with pkgs; [ coreutils gnugrep diffutils ];
    text = ''
      set -eu
      incus=${incus}
      vk_env="$1"
      dest_name="''${2:-vk.env}"

      if ! $incus info yolo >/dev/null 2>&1; then
        exit 0
      fi
      if ! $incus list --format csv -c n,s | grep -q '^yolo,RUNNING'; then
        exit 0
      fi

      $incus exec yolo -- mkdir -p /home/yj/.config/bifrost
      $incus exec yolo -- chown 1000:100 /home/yj/.config/bifrost
      tmp=$(mktemp)
      trap 'rm -f "$tmp"' EXIT
      if $incus exec yolo -- cat "/home/yj/.config/bifrost/$dest_name" > "$tmp" 2>/dev/null && cmp -s "$tmp" "$vk_env"; then
        exit 0
      fi
      $incus file push --uid 1000 --gid 100 --mode 0400 "$vk_env" "yolo/home/yj/.config/bifrost/$dest_name"
    '';
  };
in
{
  sops.secrets."bifrost/encryption_key" = secret "encryption_key";
  sops.secrets."bifrost/setup_token" = secret "setup_token";
  sops.secrets."bifrost/admin_username" = secret "admin_username";
  sops.secrets."bifrost/admin_password" = secret "admin_password";
  sops.secrets."bifrost/hands_virtual_key" = secret "hands_virtual_key";
  sops.secrets."bifrost/llm_virtual_key" = secret "llm_virtual_key";
  sops.secrets."bifrost/bailian_api_key" = secret "bailian_api_key";
  sops.secrets."bifrost/google_oauth_client_id" = secret "google_oauth_client_id";
  sops.secrets."bifrost/google_oauth_client_secret" = secret "google_oauth_client_secret";
  sops.secrets."bifrost/github_pat_edger" = secret "github_pat_edger";
  sops.secrets."bifrost/github_pat_yjpark" = secret "github_pat_yjpark";
  sops.secrets."bifrost/p2_virtual_key" = secret "p2_virtual_key";

  sops.templates."bifrost-config.json".content = builtins.toJSON bifrostConfig;
  sops.templates."bifrost-vk.env".content = ''
    BIFROST_VK=${config.sops.placeholder."bifrost/hands_virtual_key"}
  '';
  sops.templates."bifrost-git-relay.gitconfig".content = ''
    [http "http://10.100.0.4:8080/relay/"]
      extraHeader = x-bf-vk: ${config.sops.placeholder."bifrost/hands_virtual_key"}
    [http "https://bifrost.${host}.yjpark.org/relay/"]
      extraHeader = x-bf-vk: ${config.sops.placeholder."bifrost/hands_virtual_key"}
  '';
  sops.templates."bifrost-llm-vk.env".content = ''
    BIFROST_LLM_VK=${config.sops.placeholder."bifrost/llm_virtual_key"}
  '';
  sops.templates."bifrost-admin.env".content = ''
    BIFROST_ADMIN_USERNAME=${config.sops.placeholder."bifrost/admin_username"}
    BIFROST_ADMIN_PASSWORD=${config.sops.placeholder."bifrost/admin_password"}
  '';

  environment.systemPackages = [ bifrostVerify ];

  systemd.services.bifrost-seed = {
    description = "Seed Bifrost config.json and virtual keys";
    after = [ "incus.service" "sops-install-secrets.service" "network-online.target" ];
    wants = [ "incus.service" "sops-install-secrets.service" "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    restartTriggers = [
      config.sops.templates."bifrost-config.json".content
      config.sops.templates."bifrost-vk.env".content
      config.sops.templates."bifrost-llm-vk.env".content
      config.sops.templates."bifrost-admin.env".content
      config.sops.templates."bifrost-git-relay.gitconfig".content
    ];
    startLimitIntervalSec = 0;
    path = with pkgs; [ coreutils getent gnugrep diffutils curl ] ++ [ config.virtualisation.incus.package ];
    serviceConfig = {
      Type = "oneshot";
      Restart = "on-failure";
      RestartSec = 10;
    };
    script = ''
      set -eu
      incus=${incus}
      config_json=${config.sops.templates."bifrost-config.json".path}
      vk_env=${config.sops.templates."bifrost-vk.env".path}
      llm_vk_env=${config.sops.templates."bifrost-llm-vk.env".path}
      admin_env=${config.sops.templates."bifrost-admin.env".path}
      git_relay_cfg=${config.sops.templates."bifrost-git-relay.gitconfig".path}

      # Host user copies (for local harnesses and bifrost-verify-mcp).
      if id yjpark >/dev/null 2>&1; then
        host_home=$(getent passwd yjpark | cut -d: -f6)
        if [ -n "$host_home" ]; then
          install -d -o yjpark -g users -m 0700 "$host_home/.config/bifrost"
          install -o yjpark -g users -m 0400 "$vk_env" "$host_home/.config/bifrost/vk.env"
          install -o yjpark -g users -m 0400 "$llm_vk_env" "$host_home/.config/bifrost/llm-vk.env"
          install -o yjpark -g users -m 0400 "$admin_env" "$host_home/.config/bifrost/admin.env"
          install -o yjpark -g users -m 0400 "$git_relay_cfg" "$host_home/.config/bifrost/git-relay.gitconfig"
        fi
      fi

      # Push the virtual keys into yolo if that container is running.
      ${pushYoloVk}/bin/bifrost-push-yolo-vk "$vk_env" vk.env
      ${pushYoloVk}/bin/bifrost-push-yolo-vk "$llm_vk_env" llm-vk.env
      ${pushYoloVk}/bin/bifrost-push-yolo-vk "$git_relay_cfg" git-relay.gitconfig

      if ! $incus info bifrost >/dev/null 2>&1; then
        echo "bifrost container not present; skipping config seed"
        exit 0
      fi
      if ! $incus list --format csv -c n,s | grep -q '^bifrost,RUNNING'; then
        echo "bifrost container not running; skipping config seed"
        exit 0
      fi

      # Wait for systemd inside the container before restarting podman-bifrost.
      for _ in $(seq 1 30); do
        state=$($incus exec bifrost -- systemctl is-system-running 2>/dev/null || true)
        case "$state" in
          running|degraded) break ;;
        esac
        sleep 1
      done

      tmp=$(mktemp)
      trap 'rm -f "$tmp"' EXIT
      if ! $incus exec bifrost -- cat /var/lib/bifrost/config.json > "$tmp" 2>/dev/null; then
        : > "$tmp"
      fi
      if ! cmp -s "$tmp" "$config_json"; then
        $incus file push --uid 1000 --gid 0 --mode 0600 "$config_json" bifrost/var/lib/bifrost/config.json
        $incus exec bifrost -- systemctl restart podman-bifrost
        ready=0
        for _ in $(seq 1 60); do
          if curl -sf --noproxy '*' http://10.100.0.4:8080/api/version >/dev/null; then
            ready=1
            break
          fi
          sleep 1
        done
        if [ "$ready" -ne 1 ]; then
          echo "bifrost did not become ready after restart" >&2
          exit 1
        fi
      fi
    '';
  };

  # Triggering from a timer makes sops-only changes deterministic even though
  # /run/secrets is a symlink that moves to a new /run/secrets.d generation.
  # The seeder is idempotent and only restarts Bifrost when config.json differs.
  systemd.timers.bifrost-seed = {
    description = "Periodically reconcile Bifrost config and yolo virtual key";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "1min";
      OnUnitActiveSec = "2min";
      AccuracySec = "15s";
      Unit = "bifrost-seed.service";
    };
  };

  # Re-run the seeder whenever sops re-renders a template (e.g. after editing
  # the Google OAuth credentials in sops and switching).
  systemd.paths.bifrost-seed = {
    description = "Watch rendered Bifrost templates and re-seed";
    pathConfig = {
      PathChanged = [
        config.sops.templates."bifrost-config.json".path
        config.sops.templates."bifrost-vk.env".path
        config.sops.templates."bifrost-llm-vk.env".path
        config.sops.templates."bifrost-admin.env".path
        config.sops.templates."bifrost-git-relay.gitconfig".path
      ];
      Unit = "bifrost-seed.service";
    };
    wantedBy = [ "paths.target" ];
  };
}
