import json
import os
import select
import signal
import subprocess
import sys
import uuid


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

    def request(self, method, params):
        request_id = self.next_id
        self.next_id += 1
        self.send({"jsonrpc": "2.0", "id": request_id, "method": method, "params": params})
        while True:
            ready, _, _ = select.select([self.process.stdout], [], [], 15)
            if not ready:
                raise RuntimeError("kudo-mcp did not answer within 15 seconds")
            line = self.process.stdout.readline()
            if not line:
                raise RuntimeError("kudo-mcp exited during startup")
            reply = json.loads(line)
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
                "clientInfo": {"name": "dsh-puppet", "version": "1"},
            },
        )
        self.send({"jsonrpc": "2.0", "method": "notifications/initialized"})
        self.request("tools/call", {"name": "session_list", "arguments": {}})

    def close(self):
        if self.process.poll() is not None:
            return
        self.process.terminate()
        try:
            self.process.wait(timeout=3)
        except subprocess.TimeoutExpired:
            self.process.kill()
            self.process.wait()


def run_dsh(mail, dsh_session_id):
    prompt = f"""Use the kudo-puppet-enter skill for this DSH session.
The external launcher has already enabled target mode and owns mailbox waiting.
Skip the skill's Start and The wake sections. Follow On each wake and Rules for
exactly the rendered message below. Do not enable puppet mode again, install
hooks, run wait-message, or arm a background waiter. The launcher resumes this
same DSH conversation for the next message.

{mail}
"""
    command = [
        os.environ["DSH_PUPPET_DSH"],
        "headless",
        "--patch",
        os.environ["DSH_PUPPET_PATCH"],
        "--permission-mode",
        "danger-full-access",
        "--json",
    ]
    if dsh_session_id is not None:
        command.extend(["--session-id", dsh_session_id])
    command.append(prompt)

    process = subprocess.Popen(
        command,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE,
        text=True,
        bufsize=1,
    )
    for line in process.stdout:
        event = json.loads(line)
        kind = event.get("type")
        if kind == "session":
            dsh_session_id = event["sessionId"]
            print(f"dsh session: {dsh_session_id}", flush=True)
        elif kind == "text":
            print(event["text"], flush=True)
        elif kind == "tool_call":
            print(f"dsh tool: {event['tool']}", flush=True)
        elif kind == "error":
            print(f"dsh error: {event['message']}", file=sys.stderr, flush=True)
    status = process.wait()
    if status != 0:
        raise RuntimeError(f"dsh headless exited with status {status}")
    if dsh_session_id is None:
        raise RuntimeError("dsh did not report a session id")
    return dsh_session_id


def main():
    session_id = os.environ.get("KUDO_SESSION_ID") or f"dsh-{uuid.uuid4().hex}"
    os.environ["KUDO_SESSION_ID"] = session_id
    os.environ["KUDO_AGENT_HARNESS"] = "dsh"
    kudo_shim = os.environ["DSH_PUPPET_KUDO_SHIM"]
    mcp = McpSession(os.environ["DSH_PUPPET_KUDO_MCP"])

    def stop(_signum, _frame):
        raise SystemExit(0)

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)

    try:
        mcp.initialize()
        enabled = subprocess.run(
            [kudo_shim, "puppet", "enable", "--role", "target", "--session", session_id],
            check=True,
            capture_output=True,
            text=True,
        )
        fields = dict(
            (key, value)
            for key, separator, value in (line.partition("=") for line in enabled.stdout.splitlines())
            if separator
        )
        code = fields["code"]
        print(f"puppet on. id: {session_id}  code: {code}", flush=True)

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
                raise RuntimeError(f"kudo-shim wait-message exited with status {waited.returncode}")
            mail = waited.stderr.strip()
            if mail:
                dsh_session_id = run_dsh(mail, dsh_session_id)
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
