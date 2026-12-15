{ flake, config, pkgs, ... }:
let
  mirror = "s3://kudo-contexts/contexts";
  mirrorProxy = "http://10.100.0.1:21102";
  r2Env = "-%h/.config/kudo/r2.env";
  hubEnv = "-%h/.config/kudo/hub.env";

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
in
{
  imports = [ (flake.inputs.self + /mixins/home/settings/kudo-node.nix) ];

  home.packages = [ kudoCodexWake ];

  # yolo is sandboxed (outbound traffic goes through OneCLI): its kudo
  # workers run their agent CLI bypassing permissions. Only here.
  services.kudo-node.environment.KUDO_WORKER_BYPASS = "1";
  services.kudo-node.environment.KUDO_AGENT_HARNESS = "kimi";

  # Workers here need only kudo's MCP server: the user's own servers add
  # first-run prompts and nothing a check reads.
  services.kudo-node.environment.KUDO_WORKER_STRICT_MCP = "1";

  # The context store's mirror, shared by every host's yolo: the bucket and
  # region here, the key in ~/.config/kudo/r2.env (pushed by the host,
  # mixins/nixos/services/kudo-r2.nix; absent until then, and the store stays
  # local).
  services.kudo-node.environment.KUDO_CONTEXT_MIRROR = mirror;
  services.kudo-node.environment.KINORA_MIRROR_PROXY = mirrorProxy;
  services.kudo-node.environment.AWS_REGION = "auto";
  systemd.user.services.kudo-node.Service.EnvironmentFile = [ r2Env ];

  # The kudo console, reached through either host's ingress or the kudo_pc /
  # kudo_edger Cloudflare Access hostnames. It runs the release build in the
  # kudo checkout (run by hand until
  # its views settle): rebuild with
  #   dx build -p kudo-console --web --fullstack --release
  # then `systemctl --user restart kudo-console`. No login: it listens on
  # 127.0.0.1 only, and starts workers only on the yolos (pc's and edger's).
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
          "KUDO_CONSOLE_WORKER_NODES=yolo,edger::yolo"
          "KUDO_CONSOLE_HOSTS=8080.yolo.incus,kudo.yjpark.org"
          "KUDO_CONSOLE_ORIGINS=https://yolo-8080.pc.yjpark.org,https://yolo-8080.edger.yjpark.org,https://kudo_pc.yjpark.org,https://kudo_edger.yjpark.org,https://kudo.yjpark.org"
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

  # The waker: once a minute, a context whose check came due and that runs no
  # worker gets one on its wake node (kudo docs: "Due items and checks"). One
  # waker only, so it sits beside the console, on pc's yolo.
  systemd.user.services.kudo-waker = {
    Unit = {
      Description = "kudo waker (wakes a worker when a check comes due)";
      After = [ "kudo-node.service" ];
      ConditionPathExists = "%h/agents/edger/kudo/target/dx/kudo-console/release/web/server";
    };
    Service = {
      ExecStart = "${config.services.kudo-node.package}/bin/kudo-shim waker";
      Environment = [
        "KUDO_HUB_ADDR=10.100.0.1:15400"
        "KUDO_CONSOLE_WORKER_NODES=yolo,edger::yolo"
        "KUDO_CONTEXT_MIRROR=${mirror}"
        "KINORA_MIRROR_PROXY=${mirrorProxy}"
        "AWS_REGION=auto"
      ];
      EnvironmentFile = [ r2Env hubEnv ];
      Restart = "on-failure";
      RestartSec = 30;
    };
    Install.WantedBy = [ "default.target" ];
  };
}
