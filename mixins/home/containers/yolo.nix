{ flake, config, lib, pkgs, ... }:
let
  mirror = "s3://kudo-contexts/contexts";
  mirrorProxy = "http://10.100.0.1:21102";
  r2Env = "-%h/.config/kudo/r2.env";
  hubEnv = "-%h/.config/kudo/hub.env";
  # Mirrors packs/nixos/container/onecli-proxy.nix so kudo-node jobs (claude-deepseek,
  # codex recipes) inherit the same OneCLI proxy env as login shells.
  onecliNoProxy = lib.concatStringsSep "," [
    "localhost"
    "127.0.0.1"
    "::1"
    "10.100.0.4"
    "anthropic.com"
    ".anthropic.com"
    "claude.ai"
    ".claude.ai"
    "claude.com"
    ".claude.com"
    "kimi.com"
    ".kimi.com"
    "accounts.google.com"
    "googleapis.com"
    ".googleapis.com"
  ];

  # Puppet-mode wake for Codex. Claude Code uses an asyncRewake Stop hook; Codex
  # has none, but a Stop hook may answer {"decision":"block","reason":...} and the
  # turn continues with the reason as the next prompt. So block here until mail
  # arrives (`wait-message` exits 2 with the message on stderr; it is inert, exit 0
  # at once, when the session is not in puppet mode).
  kudoCodexWake = pkgs.writeShellScriptBin "kudo-codex-wake" ''
    msg=$(${config.services.kudo-node.package}/bin/kudo-shim wait-message 2>&1 >/dev/null </dev/null)
    rc=$?
    if [ "$rc" -eq 2 ] && [ -n "$msg" ]; then
      ${pkgs.jq}/bin/jq -n --arg r "$msg" '{decision: "block", reason: $r}'
    fi
    exit 0
  '';

  # `puppet-targets`: the live puppet-mode sessions on this machine with their
  # six-digit codes, so a driver never needs the codes pasted in. Puppet state
  # files are plain files under ~/.local/state/kudo (same machine = readable); the
  # live list comes from the hub's session_list over the shim, because state files
  # of dead sessions stay behind. The code only keeps stray mail out (not a security
  # boundary, see kudo's puppet doc), so reading it locally gives away nothing.
  puppetTargets = pkgs.writeShellScriptBin "puppet-targets" ''
    exec ${pkgs.python3}/bin/python3 -I ${puppetTargetsPy} "$@"
  '';
  puppetTargetsPy = pkgs.writeText "puppet-targets.py" ''
    import json, os, re, subprocess, sys

    shim = "${config.kudoMcp.wrapper}/bin/kudo-mcp"
    state_dir = os.path.expanduser("~/.local/state/kudo/sessions/leases/puppet")


    def live_sessions():
        p = subprocess.Popen([shim], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                             stderr=subprocess.DEVNULL, text=True)
        msgs = [
            {"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {
                "protocolVersion": "2025-03-26", "capabilities": {},
                "clientInfo": {"name": "puppet-targets", "version": "1"}}},
            {"jsonrpc": "2.0", "method": "notifications/initialized"},
            {"jsonrpc": "2.0", "id": 2, "method": "tools/call",
             "params": {"name": "session_list", "arguments": {}}},
        ]
        p.stdin.write("".join(json.dumps(m) + "\n" for m in msgs))
        p.stdin.flush()
        text = ""
        for line in p.stdout:
            try:
                e = json.loads(line)
            except ValueError:
                continue
            if e.get("id") == 2:
                text = "".join(c.get("text", "") for c in e["result"]["content"])
                break
        p.kill()
        out = {}
        for line in text.splitlines():
            m = re.match(r"(\S+) on (\S+) · (\S+) · (.*)", line)
            if m:
                out[m.group(1)] = (m.group(2), m.group(3), m.group(4))
        return out


    def read_state(path):
        d = {}
        for line in open(path).read().splitlines():
            k, _, v = line.partition("=")
            d[k] = v
        return d


    live = live_sessions()
    rows = []
    for name in sorted(os.listdir(state_dir)) if os.path.isdir(state_dir) else []:
        if not name.endswith(".state"):
            continue
        sid = name[: -len(".state")]
        st = read_state(os.path.join(state_dir, name))
        if st.get("role") != "target" or sid not in live:
            continue
        node, harness, ws = live[sid]
        rows.append((ws, sid, st.get("code", ""), st.get("controller", ""), harness))

    if "--json" in sys.argv:
        print(json.dumps([dict(workspace=w, id=i, code=c, controller=k, harness=h)
                          for w, i, c, k, h in rows]))
    elif not rows:
        print("no live puppet targets (start one with /kudo-puppet-enter)")
    else:
        for w, i, c, k, h in rows:
            print(f"{i}  code={c}  {h:7} {w}" + (f"  (driven by {k[:8]})" if k else ""))
  '';

  # Minimal zellij config for `zellij-puppet`: suppress upgrade modals/tips and
  # session resurrection, while keeping default keybinds for YJ when attaching.
  zellijPuppetConfig = pkgs.writeText "zellij-puppet.kdl" ''
    show_release_notes false
    show_startup_tips false
    session_serialization false
  '';

  puppetRunner = pkgs.writeShellScript "kudo-puppet-run" ''
    if [ "$#" -lt 1 ]; then
      printf 'kudo-puppet-run needs a harness and command\n' >&2
      exit 2
    fi
    harness="$1"
    shift
    if [ -z "''${KUDO_SESSION_ID:-}" ]; then
      KUDO_SESSION_ID="$(${pkgs.coreutils}/bin/cat /proc/sys/kernel/random/uuid)"
    fi
    export KUDO_SESSION_ID
    export KUDO_AGENT_HARNESS="$harness"
    ${config.services.kudo-node.package}/bin/kudo-shim puppet enter --session "$KUDO_SESSION_ID" --harness "$harness" || exit 1
    exec "$@"
  '';

  # Attachable zellij wrapper for puppet jobs (`zellij-puppet [--label <variant>] <harness argv...>`).
  # Bare zellij daemonizes its server (own pgid/sid, ppid 1), so killing the job
  # leaves the server and agent running. This wrapper names each session uniquely,
  # prints the name for scrollback, records it in KUDO_PUPPET_NAME_FILE (which
  # kudo-shim rewrites when renaming the session on pairing), runs a single
  # close_on_exit pane in $PWD, and traps TERM/INT/HUP/EXIT to kill and delete
  # both the current and launch session names cleanly.
  zellijPuppet = pkgs.writeShellScriptBin "zellij-puppet" ''
    label=""
    if [ "$#" -ge 2 ] && [ "$1" = "--label" ]; then
      label="$2"
      shift 2
    fi

    harness="unknown"
    if [ "$#" -ge 2 ] && [ "$1" = "--harness" ]; then
      harness="$2"
      shift 2
    fi

    if [ "$#" -lt 1 ]; then
      printf 'usage: zellij-puppet [--label <variant>] --harness <name> <command> [args...]\n' >&2
      exit 2
    fi

    export KUDO_PUPPET_CONFIG="zellij-puppet --label $label --harness $harness $*"
    if [ ! -x "${pkgs.zellij}/bin/zellij" ] || [ ! -t 0 ] || [ ! -t 1 ]; then
      exec ${puppetRunner} "$harness" "$@"
    fi

    dir_raw="$(${pkgs.coreutils}/bin/basename "$PWD")"
    label_s="$(printf '%s' "''${label:-agent}" | ${pkgs.coreutils}/bin/tr -c 'A-Za-z0-9_-' '-')"
    dir_s="$(printf '%s' "$dir_raw" | ${pkgs.coreutils}/bin/tr -c 'A-Za-z0-9_-' '-')"
    hex="$(${pkgs.coreutils}/bin/od -An -tx1 -N2 /dev/urandom | ${pkgs.coreutils}/bin/tr -d ' \n')"
    S="$(printf 'puppet.%s.%s.%s' "$label_s" "$dir_s" "$hex" | ${pkgs.coreutils}/bin/cut -c1-60)"
    printf '%s\n' "$S"

    NAME_FILE="$(${pkgs.coreutils}/bin/mktemp "''${TMPDIR:-/tmp}/zellij-puppet-name-XXXXXX")"
    printf '%s\n' "$S" > "$NAME_FILE"
    LAYOUT="$(${pkgs.coreutils}/bin/mktemp "''${TMPDIR:-/tmp}/zellij-puppet-XXXXXX.kdl")"

    export KUDO_PUPPET_LABEL="$label"
    export KUDO_PUPPET_DIR="$dir_raw"
    export KUDO_PUPPET_NAME_FILE="$NAME_FILE"

    cleaned=0
    cleanup() {
      if [ "$cleaned" -eq 1 ]; then
        return
      fi
      cleaned=1
      cur=""
      if [ -r "$NAME_FILE" ]; then
        cur="$(${pkgs.coreutils}/bin/tr -d '\r\n' < "$NAME_FILE")"
      fi
      if [ -n "$cur" ] && [ "$cur" != "$S" ]; then
        ${pkgs.zellij}/bin/zellij kill-session "$cur" >/dev/null 2>&1 || true
        ${pkgs.zellij}/bin/zellij delete-session --force "$cur" >/dev/null 2>&1 || true
      fi
      ${pkgs.zellij}/bin/zellij kill-session "$S" >/dev/null 2>&1 || true
      ${pkgs.zellij}/bin/zellij delete-session --force "$S" >/dev/null 2>&1 || true
      ${pkgs.coreutils}/bin/rm -f "$NAME_FILE" "$LAYOUT"
    }
    trap cleanup TERM INT HUP EXIT

    kdl_quote() {
      ${pkgs.jq}/bin/jq -Rn --arg s "$1" '$s'
    }

    cmd_q="$(kdl_quote ${puppetRunner})"
    cwd_q="$(kdl_quote "$PWD")"

    {
      printf 'layout {\n'
      printf '    pane command=%s cwd=%s close_on_exit=true {\n' "$cmd_q" "$cwd_q"
      printf '        args %s' "$(kdl_quote "$harness")"
      for arg in "$@"; do
        printf ' %s' "$(kdl_quote "$arg")"
      done
      printf '\n'
      printf '    }\n'
      printf '}\n'
    } > "$LAYOUT"

    rc=0
    ${pkgs.zellij}/bin/zellij \
      --config "${zellijPuppetConfig}" \
      --session "$S" \
      --new-session-with-layout "$LAYOUT" || rc=$?
    exit "$rc"
  '';

  claudePuppetHooksPath = "${config.home.homeDirectory}/.config/kudo-puppet/claude-hooks.json";
  puppetVariants = [
    {
      name = "claude-deepseek";
      argv = "zellij-puppet --label claude-deepseek --harness claude claude-deepseek --dangerously-skip-permissions --settings ${claudePuppetHooksPath} /kudo-puppet-enter";
    }
    {
      name = "claude-bailian";
      argv = "zellij-puppet --label claude-bailian --harness claude claude-bailian --dangerously-skip-permissions --settings ${claudePuppetHooksPath} /kudo-puppet-enter";
    }
    {
      name = "codex";
      # A spawned session cannot answer Codex's one-time hook-trust prompt, and
      # the puppet wake is a Stop hook.
      argv = ''zellij-puppet --label codex --harness codex codex --dangerously-bypass-approvals-and-sandbox --dangerously-bypass-hook-trust "$kudo-puppet-enter"'';
    }
    {
      name = "codex-deepseek";
      # Same as codex, through the DeepSeek profile + OneCLI placeholder key.
      argv = ''zellij-puppet --label codex-deepseek --harness codex codex-deepseek --dangerously-bypass-approvals-and-sandbox --dangerously-bypass-hook-trust "$kudo-puppet-enter"'';
    }
    {
      name = "codex-bailian";
      # Same as codex, through the Bailian profile + Bifrost llm virtual key.
      argv = ''zellij-puppet --label codex-bailian --harness codex codex-bailian --dangerously-bypass-approvals-and-sandbox --dangerously-bypass-hook-trust "$kudo-puppet-enter"'';
    }
    {
      name = "dsh-bailian";
      argv = "zellij-puppet --label dsh-bailian --harness dsh dsh-puppet";
    }
    {
      name = "hands_bailian";
      argv = "zellij-puppet --label hands_bailian --harness dsh ${pkgs.coreutils}/bin/env DSH_PUPPET_WEB_URL=http://10.100.0.100:3081 dsh-puppet";
    }
    {
      name = "agy-neon";
      argv = "zellij-puppet --label agy-neon --harness agy agy-puppet --model gemini-4-neon-high --dangerously-skip-permissions -i /kudo-puppet-enter";
    }
  ];
  puppetsMarker = "// managed by home flakes: refreshed on switch; delete this line to keep your edits";
  puppetsStyx = pkgs.writeText "puppets.styx" ''
    ${puppetsMarker}
    // Choice recipes for yolo: re-read on every start, no daemon restart or flake switch.
    // Expanded argv still passes the node's exact-argv rule gate; cwd choices add no rules.
    recipes (
      {
        name puppet
        about "spawn a yolo puppet session in a chosen repo and harness"
        human_view @Terminal
        variants {
          ${lib.concatMapStringsSep "\n      " (v: "${v.name} (${v.argv})") puppetVariants}
        }
        cwds (
          "/home/yj/agents/edger/hub"
          "/home/yj/agents/edger/jig"
          "/home/yj/agents/edger/kinora"
          "/home/yj/agents/edger/kudo"
          "/home/yj/agents/edger/kura"
          "/home/yj/agents/edger/moco"
          "/home/yj/agents/edger/tsui"
          "/home/yj/agents/flakes"
          "/home/yj/agents/hands"
          "/home/yj/agents/irori"
        )
      }
    )
  '';
in
{
  imports = [ (flake.inputs.self + /mixins/home/settings/kudo-node.nix) ];

  home.packages = [ kudoCodexWake puppetTargets zellijPuppet ];

  # Stable-path Claude puppet hooks loaded via `--settings` from turn one so a
  # fresh spawn wakes on mail without waiting for `.claude/settings.local.json`.
  home.file.".config/kudo-puppet/claude-hooks.json".source =
    (pkgs.formats.json { }).generate "claude-puppet-hooks.json" {
      hooks = {
        Stop = [{
          hooks = [{
            type = "command";
            command = "kudo-shim wait-message";
            timeout = 86400;
            asyncRewake = true;
          }];
        }];
        UserPromptSubmit = [{
          hooks = [{
            type = "command";
            command = "kudo-shim puppet notify user-prompt-submit";
            timeout = 10;
          }];
        }];
        Notification = [{
          hooks = [{
            type = "command";
            command = "kudo-shim puppet notify notification";
            timeout = 10;
          }];
        }];
        PostToolUse = [{
          hooks = [{
            type = "command";
            command = "kudo-shim puppet notify post-tool-use";
            timeout = 10;
          }];
        }];
      };
    };

  home.activation.kudoNodePuppetsStyx = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    puppets_dst="${config.home.homeDirectory}/.local/state/kudo-node/puppets.styx"
    if [ ! -e "$puppets_dst" ] || ${pkgs.gnugrep}/bin/grep -qxF ${lib.escapeShellArg puppetsMarker} "$puppets_dst"; then
      run ${pkgs.coreutils}/bin/mkdir -p "$(${pkgs.coreutils}/bin/dirname "$puppets_dst")"
      run ${pkgs.coreutils}/bin/install -m 0644 "${puppetsStyx}" "$puppets_dst"
    fi
  '';

  # Default agent harness for puppet sessions.
  services.kudo-node.environment.KUDO_AGENT_HARNESS = "kimi";

  # RFC-0008 embedded fleet (Nix profile generations only; no repos, no incus).
  services.kudo-node.environment.KUDO_FLEET_ENABLED = "1";
  services.kudo-node.environment.KUDO_FLEET_STATUS_INTERVAL_SECS = "60";

  # Puppets spawned with worktree:true get <root>/<repo>-<variant>-<hex> on
  # branch puppet/<hex>; kudo-node creates the dir itself. Codex and Claude Code
  # trust a worktree via its main repo; DSH has no project-trust prompt.
  services.kudo-node.environment.KUDO_NODE_WORKTREE_ROOT =
    "${config.home.homeDirectory}/agents/_wt";

  # The context store's mirror, shared by every host's yolo: the bucket and
  # region here, the key in ~/.config/kudo/r2.env (pushed by the host,
  # mixins/nixos/services/kudo-r2.nix; absent until then, and the store stays
  # local).
  services.kudo-node.environment.KUDO_CONTEXT_MIRROR = mirror;
  services.kudo-node.environment.KINORA_MIRROR_PROXY = mirrorProxy;
  services.kudo-node.environment.AWS_REGION = "auto";

  # OneCLI proxy env for node-started jobs on yolo (see packs/nixos/container/onecli-proxy.nix).
  services.kudo-node.environment.NODE_EXTRA_CA_CERTS = "/var/lib/onecli/ca.crt";
  services.kudo-node.environment.NODE_USE_ENV_PROXY = "1";
  services.kudo-node.environment.NO_PROXY = onecliNoProxy;
  services.kudo-node.environment.no_proxy = onecliNoProxy;
  services.kudo-node.environment.SSL_CERT_FILE = "/var/lib/ingress/ca-bundle.crt";

  systemd.user.services.kudo-node.Service.EnvironmentFile = [
    r2Env
    "-/etc/onecli-proxy-auth"
  ];

  # These match the `puppet` choice recipe in the node's puppets.styx;
  # cwd is not part of a rule, the recipe's cwd list limits paths.
  services.kudo-node.extraRules = ''
    allow (
      ${lib.concatMapStringsSep "\n  " (v: "(${v.argv})") puppetVariants}
    )
  '';

  # The kudo console, reached through either host's ingress or the kudo_pc /
  # kudo_edger Cloudflare Access hostnames. It runs the release build in the
  # kudo checkout (run by hand until
  # its views settle): rebuild with
  #   dx build -p kudo-console --web --fullstack --release
  # then `systemctl --user restart kudo-console`. No login: it listens on
  # 127.0.0.1 only.
  systemd.user.services.kudo-console =
    let
      web = "%h/agents/edger/kudo/target/dx/kudo-console/release/web";
    in
    {
      Unit = {
        Description = "kudo console (the release build in the kudo checkout)";
        After = [ "kudo-node.service" ];
        # Only where the console is built (yolo's config is shared by every
        # host's yolo; the console runs on pc's).
        ConditionPathExists = "${web}/server";
      };
      Service = {
        WorkingDirectory = web;
        ExecStart = "${web}/server";
        Environment = [
          "PORT=8080"
          "KUDO_HUB_ADDR=10.100.0.1:15400"
          "HUB_PRIVATE_KEY_FILE=${config.services.kudo-node.privateKeyFile}"
          "KUDO_CONSOLE_HOSTS=8080.yolo.incus,kudo.yjpark.org"
          "KUDO_CONSOLE_ORIGINS=https://yolo-8080.pc.yjpark.org,https://yolo-8080.edger.yjpark.org,https://kudo_pc.yjpark.org,https://kudo_edger.yjpark.org,https://kudo.yjpark.org,https://kudo.pc.yjpark.org,https://kudo.edger.yjpark.org"
          "KUDO_CONTEXT_MIRROR=${mirror}"
          "KINORA_MIRROR_PROXY=${mirrorProxy}"
          "AWS_REGION=auto"
        ];
        EnvironmentFile = [ r2Env hubEnv ];
        Restart = "on-failure";
        RestartSec = 5;
      };
      Install.WantedBy = [ "default.target" ];
    };

}
