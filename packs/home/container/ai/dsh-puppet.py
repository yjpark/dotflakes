import json
import os
import re
import select
import signal
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid


MESSAGE_RE = re.compile(
    r"^Message (\S+) from (\S+) on node (\S+):\n\n(.*)\n\nReply with `session_send` to \S+ if useful\.$",
    re.DOTALL,
)
HELLO_RE = re.compile(r"^PUPPET\s+HELLO\s+(\S+)\s+FROM\s+(\S+)\s*$")
QUIT_RE = re.compile(r"^PUPPET\s+(\S+)\s+QUIT\s*$")
PROMPT_RE = re.compile(r"^PUPPET\s+(\S+)\s+#(\d+):\s*(.*)$", re.DOTALL)


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


class DshRpcError(RuntimeError):
    def __init__(self, code, message):
        super().__init__(f"{code}: {message}")
        self.code = code
        self.message = message


class McpSession:
    def __init__(self, command):
        self.process = subprocess.Popen(
            [command],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            text=True,
            bufsize=1,
        )
        self.next_id = 1

    def send(self, message):
        self.process.stdin.write(json.dumps(message) + "\n")
        self.process.stdin.flush()

    def request(self, method, params, timeout=30):
        request_id = self.next_id
        self.next_id += 1
        self.send({"jsonrpc": "2.0", "id": request_id, "method": method, "params": params})
        deadline = time.monotonic() + timeout
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise RuntimeError(f"kudo-mcp did not answer {method} within {timeout}s")
            ready, _, _ = select.select([self.process.stdout], [], [], remaining)
            if not ready:
                raise RuntimeError(f"kudo-mcp did not answer {method} within {timeout}s")
            line = self.process.stdout.readline()
            if not line:
                raise RuntimeError("kudo-mcp exited unexpectedly")
            try:
                reply = json.loads(line)
            except json.JSONDecodeError:
                continue
            if reply.get("id") != request_id:
                continue
            if "error" in reply:
                raise RuntimeError(reply["error"]["message"])
            return reply["result"]

    def initialize(self):
        self.request(
            "initialize",
            {
                "protocolVersion": "2025-03-26",
                "capabilities": {},
                "clientInfo": {"name": "dsh-puppet", "version": "2"},
            },
        )
        self.send({"jsonrpc": "2.0", "method": "notifications/initialized"})
        self.request("tools/call", {"name": "session_list", "arguments": {}})

    def session_send(self, target, body, msg_id):
        result = self.request(
            "tools/call",
            {
                "name": "session_send",
                "arguments": {"target": target, "id": msg_id, "body": body},
            },
        )
        if result.get("isError"):
            text = "".join(
                block.get("text", "")
                for block in result.get("content", [])
                if isinstance(block, dict)
            )
            raise RuntimeError(f"session_send failed: {text}")
        return result

    def close(self):
        if self.process.poll() is not None:
            return
        self.process.terminate()
        try:
            self.process.wait(timeout=3)
        except subprocess.TimeoutExpired:
            self.process.kill()
            self.process.wait()


class DshWebClient:
    def __init__(self, base_url, journalctl_bin):
        self.base_url = base_url.rstrip("/")
        self.journalctl_bin = journalctl_bin
        default_unit = (
            "dsh-web-hands.service"
            if urllib.parse.urlparse(base_url).port == 3081
            else "dsh-web.service"
        )
        self.journal_unit = os.environ.get("DSH_PUPPET_WEB_UNIT", default_unit)
        self.cookie = None
        self._no_redirect_opener = urllib.request.build_opener(NoRedirect())

    def _read_launch_token(self):
        proc = subprocess.run(
            [
                self.journalctl_bin,
                "--user-unit",
                self.journal_unit,
                "--grep",
                "^dsh web: https://",
                "-n",
                "1",
                "--no-pager",
                "--output=cat",
            ],
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
        )
        if proc.returncode != 0:
            raise RuntimeError(
                f"failed to read dsh-web launch URL from journalctl: {proc.stderr.strip()}"
            )
        line = proc.stdout.strip()
        prefix = "dsh web: "
        if not line.startswith(prefix):
            raise RuntimeError(f"dsh-web has not published a launch URL (got: {line!r})")
        url = line[len(prefix) :].strip()
        params = urllib.parse.parse_qs(urllib.parse.urlparse(url).query)
        tokens = params.get("token")
        if not tokens:
            raise RuntimeError(f"dsh-web launch URL missing token query param: {url}")
        return tokens[0]

    def authenticate(self):
        token = self._read_launch_token()
        url = (
            f"{self.base_url}/connect?token="
            f"{urllib.parse.quote(token, safe='')}&interactions=none"
        )
        req = urllib.request.Request(url, method="GET")
        try:
            resp = self._no_redirect_opener.open(req, timeout=15)
            headers = resp.headers
        except urllib.error.HTTPError as err:
            if err.code not in (301, 302, 303, 307, 308):
                body = err.read().decode("utf-8", errors="replace").strip()
                raise RuntimeError(f"dsh-web /connect failed ({err.code}): {body}") from err
            headers = err.headers

        cookies = headers.get_all("Set-Cookie") or []
        for header in cookies:
            pair = header.split(";", 1)[0].strip()
            if pair.startswith("dsh-auth-"):
                self.cookie = pair
                return
        raise RuntimeError(f"dsh-web /connect did not return a dsh-auth cookie (got: {cookies!r})")

    def rpc(self, method, args, timeout=60, _retry_auth=True):
        if self.cookie is None:
            self.authenticate()

        payload = json.dumps(
            {
                "type": "client-request",
                "rpcId": str(uuid.uuid4()),
                "method": method,
                "payload": {"args": args},
            }
        ).encode("utf-8")
        req = urllib.request.Request(
            f"{self.base_url}/api/{method}",
            data=payload,
            headers={
                "Content-Type": "application/json",
                "Cookie": self.cookie,
            },
            method="POST",
        )
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                raw = resp.read().decode("utf-8")
        except urllib.error.HTTPError as err:
            if err.code in (401, 403) and _retry_auth:
                self.cookie = None
                return self.rpc(method, args, timeout=timeout, _retry_auth=False)
            body = err.read().decode("utf-8", errors="replace").strip()
            raise RuntimeError(f"dsh-web RPC {method} HTTP {err.code}: {body}") from err

        data = json.loads(raw)
        result = data.get("result") or {}
        if not result.get("ok"):
            err_obj = result.get("error") or {}
            raise DshRpcError(
                err_obj.get("code", "unknown"),
                err_obj.get("message", raw),
            )
        return result.get("value")

    def create_puppet_session(self, cwd, title, provider, model, preset):
        created = self.rpc("session/create", {"request": {"cwd": cwd}})
        dsh_session_id = created["sessionId"]

        self.rpc(
            "session/rename",
            {"request": {"sessionId": dsh_session_id, "title": title}},
        )
        self.rpc(
            "session/selectModel",
            {
                "request": {
                    "sessionId": dsh_session_id,
                    "provider": provider,
                    "model": model,
                }
            },
        )
        try:
            self.rpc(
                "permissionPresets/set",
                {"request": {"sessionId": dsh_session_id, "preset": preset}},
            )
        except (DshRpcError, RuntimeError):
            self.rpc(
                "commands/execute",
                {
                    "agentId": dsh_session_id,
                    "line": f"/permission {preset}",
                    "submittedAttachments": [],
                },
            )
        return dsh_session_id

    def run_turn(self, dsh_session_id, prompt_text, on_input_required=None):
        before = self.rpc("session/state", {"request": {"sessionId": dsh_session_id}})
        baseline = int(before.get("cursor", 0))

        self.rpc(
            "session/prompt",
            {
                "request": {
                    "requestId": str(uuid.uuid4()),
                    "sessionId": dsh_session_id,
                    "mode": "queue",
                    "content": [{"type": "text", "text": prompt_text}],
                }
            },
        )

        idle_without_reply = 0
        notified_input = False
        wait_records = []
        cursor = baseline

        while True:
            wait_res = self.rpc(
                "session/wait",
                {
                    "request": {
                        "sessionId": dsh_session_id,
                        "timeoutMs": 30000,
                        "afterSeq": baseline,
                        "maxMessages": 50,
                    }
                },
                timeout=45,
            )
            reason = wait_res.get("reason")
            cur_state = wait_res.get("state") or {}
            wait_records = (wait_res.get("output") or {}).get("records") or []
            running = bool(cur_state.get("running"))
            queue = cur_state.get("queue") or []
            cursor = int(cur_state.get("cursor", cursor))

            if reason == "input-required":
                if not notified_input and on_input_required is not None:
                    on_input_required(cur_state.get("pendingInput"))
                    notified_input = True
                time.sleep(2.0)
                continue

            if reason == "timeout":
                notified_input = False
                continue

            if running or queue:
                time.sleep(0.5)
                continue

            if wait_records:
                break

            idle_without_reply += 1
            if idle_without_reply >= 20:
                break
            time.sleep(0.5)

        return self._extract_reply(dsh_session_id, baseline, cursor, wait_records)

    def _extract_reply(self, dsh_session_id, baseline, cursor, wait_records):
        events_records = []
        if cursor > baseline:
            try:
                events = self.rpc(
                    "session/events",
                    {
                        "request": {
                            "address": {"kind": "session", "sessionId": dsh_session_id},
                            "throughSeq": cursor,
                            "maxMessages": 50,
                        }
                    },
                )
                events_records = events.get("records") or []
            except (DshRpcError, RuntimeError):
                events_records = []

        append_texts = []
        any_texts = []
        for rec in events_records:
            event = rec.get("event") if isinstance(rec, dict) else None
            if not isinstance(event, dict):
                continue
            if event.get("type") != "assistant/message":
                continue
            seq = event.get("seq")
            if isinstance(seq, int) and seq <= baseline:
                continue
            text = _extract_text_from_event(event)
            if not text:
                continue
            any_texts.append(text)
            if event.get("surfaceOp") == "append":
                append_texts.append(text)

        if append_texts:
            return append_texts[-1]
        if any_texts:
            return any_texts[-1]

        # Fallback to newest-first assistant records returned directly by session/wait.
        for rec in wait_records:
            event = rec.get("event") if isinstance(rec, dict) else None
            if not isinstance(event, dict):
                continue
            text = _extract_text_from_event(event)
            if text:
                return text

        return "(dsh session finished with no assistant text)"


def _extract_text_from_event(event):
    data = event.get("data") or {}
    msg = data.get("message") or {}
    content = msg.get("content")
    if isinstance(content, str):
        return content.strip()
    if isinstance(content, list):
        parts = []
        for block in content:
            if isinstance(block, dict) and block.get("type") == "text":
                text = block.get("text")
                if isinstance(text, str):
                    parts.append(text)
        return "".join(parts).strip()
    return ""


def parse_mail(rendered):
    match = MESSAGE_RE.match(rendered.strip())
    if not match:
        return None
    return {
        "id": match.group(1),
        "sender": match.group(2),
        "node": match.group(3),
        "body": match.group(4),
    }


def sender_matches_claimed(envelope_sender, claimed_id):
    return envelope_sender == claimed_id or envelope_sender.endswith(f"::{claimed_id}")


def puppet_state(kudo_shim, session_id, controller, seq=None):
    cmd = [kudo_shim, "puppet", "state", "--session", session_id, "--controller", controller]
    if seq is not None:
        cmd.extend(["--seq", str(seq)])
    try:
        subprocess.run(
            cmd,
            check=True,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            timeout=15,
        )
    except subprocess.TimeoutExpired:
        print(f"puppet state timed out after 15s (seq={seq}); continuing", file=sys.stderr, flush=True)


def main():
    session_id = os.environ.get("KUDO_SESSION_ID") or f"dsh-{uuid.uuid4().hex}"
    os.environ["KUDO_SESSION_ID"] = session_id
    os.environ["KUDO_AGENT_HARNESS"] = "dsh"

    kudo_shim = os.environ["DSH_PUPPET_KUDO_SHIM"]
    kudo_mcp = os.environ["DSH_PUPPET_KUDO_MCP"]
    cwd = os.getcwd()
    default_web_url = (
        "http://10.100.0.100:3081"
        if os.path.realpath(cwd) == "/home/yj/agents/hands"
        else "http://10.100.0.100:3080"
    )
    web_url = os.environ.get("DSH_PUPPET_WEB_URL", default_web_url)
    provider = os.environ.get("DSH_PUPPET_PROVIDER", "qwen-token-plan-individual-cn")
    model = os.environ.get("DSH_PUPPET_MODEL", "deepseek-v4.1-flash")
    permission_preset = os.environ.get("DSH_PUPPET_PERMISSION_PRESET", "danger-full-access")
    journalctl_bin = os.environ.get("DSH_PUPPET_JOURNALCTL", "journalctl")

    label = os.environ.get("KUDO_PUPPET_LABEL") or "dsh"
    short_id = session_id.removeprefix("dsh-")[:8]
    session_title = f"puppet · {label} · {os.path.basename(cwd)} ({short_id})"

    mcp = McpSession(kudo_mcp)
    web = DshWebClient(web_url, journalctl_bin)

    def stop(_signum, _frame):
        raise SystemExit(0)

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)

    try:
        mcp.initialize()

        def target_fields():
            status = subprocess.run(
                [kudo_shim, "puppet", "status", "--session", session_id],
                check=True,
                capture_output=True,
                text=True,
            )
            return dict(
                (key, value)
                for key, separator, value in (
                    line.partition("=") for line in status.stdout.splitlines()
                )
                if separator
            )

        status = subprocess.run(
            [kudo_shim, "puppet", "status", "--session", session_id],
            capture_output=True,
            text=True,
        )
        if status.returncode != 0 or "role=target" not in status.stdout.splitlines():
            subprocess.run(
                [
                    kudo_shim,
                    "puppet",
                    "enter",
                    "--harness",
                    "dsh",
                    "--session",
                    session_id,
                ],
                check=True,
                capture_output=True,
                text=True,
            )
        fields = target_fields()
        code = fields["code"]
        nonce = fields["nonce"]
        print(f"puppet on. id: {session_id}  code: {code}", flush=True)

        controller = None
        last_seq = 0
        wrong_codes = 0
        dsh_session_id = None

        while True:
            waited = subprocess.run(
                [kudo_shim, "wait-message", "--session", session_id],
                stdin=subprocess.DEVNULL,
                capture_output=True,
                text=True,
            )
            if waited.returncode == 0:
                if waited.stderr.strip():
                    print(waited.stderr.strip(), file=sys.stderr, flush=True)
                break
            if waited.returncode != 2:
                raise RuntimeError(
                    f"kudo-shim wait-message exited with status {waited.returncode}: {waited.stderr.strip()}"
                )

            mail = waited.stderr.strip()
            if not mail:
                continue

            parsed = parse_mail(mail)
            if parsed is None:
                print(f"[mail] {mail}", flush=True)
                continue

            msg_id = parsed["id"]
            sender = parsed["sender"]
            body = parsed["body"].strip()
            if not body.startswith("PUPPET "):
                print(f"[mail from {sender}] {body}", flush=True)
                continue

            hello_m = HELLO_RE.match(body)
            if hello_m:
                recv_code, claimed_id = hello_m.group(1), hello_m.group(2)
                if recv_code != code or not sender_matches_claimed(sender, claimed_id):
                    wrong_codes += 1
                    print(f"refused HELLO from {sender} (wrong code or id mismatch)", flush=True)
                    try:
                        mcp.session_send(sender, "PUPPET DENIED", f"puppet-denied-{msg_id}")
                    except RuntimeError as err:
                        print(f"failed to send PUPPET DENIED: {err}", file=sys.stderr, flush=True)
                    if wrong_codes >= 3:
                        try:
                            mcp.session_send(sender, "PUPPET BYE", f"puppet-bye-{nonce}")
                        except RuntimeError:
                            pass
                        print("puppet mode closed after 3 wrong codes.", flush=True)
                        break
                    continue

                wrong_codes = 0
                old_controller = controller
                if old_controller and old_controller != sender:
                    try:
                        mcp.session_send(
                            old_controller,
                            "PUPPET BYE",
                            f"puppet-bye-{nonce}-{old_controller}",
                        )
                    except RuntimeError:
                        pass
                if old_controller != sender:
                    puppet_state(kudo_shim, session_id, sender, seq=0)
                    controller = sender
                    last_seq = 0
                    if old_controller:
                        print(f"{old_controller} was replaced by {sender}", flush=True)
                    else:
                        print(f"{sender} is driving", flush=True)
                else:
                    puppet_state(kudo_shim, session_id, sender)
                    print(f"{sender} reconnected (seq={last_seq})", flush=True)

                mcp.session_send(sender, "PUPPET OK", f"puppet-ok-{msg_id}")
                continue

            quit_m = QUIT_RE.match(body)
            if quit_m:
                recv_code = quit_m.group(1)
                if sender != controller:
                    print(f"ignored QUIT from non-controller {sender}", flush=True)
                    continue
                if recv_code != code:
                    wrong_codes += 1
                    mcp.session_send(sender, "PUPPET DENIED", f"puppet-denied-{msg_id}")
                    if wrong_codes >= 3:
                        mcp.session_send(sender, "PUPPET BYE", f"puppet-bye-{nonce}")
                        break
                    continue
                mcp.session_send(sender, "PUPPET BYE", f"puppet-bye-{nonce}")
                print("controller left.", flush=True)
                break

            prompt_m = PROMPT_RE.match(body)
            if prompt_m:
                recv_code = prompt_m.group(1)
                seq = int(prompt_m.group(2))
                prompt_text = prompt_m.group(3).strip()

                if sender != controller:
                    print(f"refused prompt #{seq} from non-controller {sender}", flush=True)
                    continue
                if recv_code != code:
                    wrong_codes += 1
                    mcp.session_send(sender, "PUPPET DENIED", f"puppet-denied-{msg_id}")
                    if wrong_codes >= 3:
                        mcp.session_send(sender, "PUPPET BYE", f"puppet-bye-{nonce}")
                        break
                    continue
                wrong_codes = 0

                if seq <= last_seq:
                    print(f"skipped duplicate/old prompt #{seq} (last_seq={last_seq})", flush=True)
                    continue

                print(f"[#{seq}] running prompt ({len(prompt_text)} chars)...", flush=True)

                def notify_waiting(pending):
                    detail = "approval/question pending in dsh-web"
                    if isinstance(pending, dict) and pending.get("kind"):
                        detail = f"{pending['kind']} pending in dsh-web"
                    try:
                        mcp.session_send(
                            controller,
                            f"PUPPET STATUS #{seq}: waiting — {detail}",
                            f"status-{msg_id}-waiting",
                        )
                    except RuntimeError as err:
                        print(f"status send failed: {err}", file=sys.stderr, flush=True)

                try:
                    if dsh_session_id is None:
                        dsh_session_id = web.create_puppet_session(
                            cwd=cwd,
                            title=session_title,
                            provider=provider,
                            model=model,
                            preset=permission_preset,
                        )
                        print(f"dsh-web session: {dsh_session_id} ({session_title})", flush=True)

                    answer = web.run_turn(
                        dsh_session_id,
                        prompt_text,
                        on_input_required=notify_waiting,
                    )
                except Exception as err:
                    print(f"[#{seq}] dsh-web error: {err}", file=sys.stderr, flush=True)
                    answer = f"[dsh-puppet error] {err}"

                puppet_state(kudo_shim, session_id, controller, seq=seq)
                last_seq = seq
                mcp.session_send(
                    controller,
                    f"PUPPET REPLY #{seq}: {answer}",
                    f"reply-{msg_id}",
                )
                print(f"[#{seq}] replied ({len(answer)} chars)", flush=True)
                continue

            print(f"[unrecognized PUPPET msg from {sender}] {body}", flush=True)
    finally:
        subprocess.run(
            [kudo_shim, "puppet", "disable", "--session", session_id],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        mcp.close()


if __name__ == "__main__":
    main()
