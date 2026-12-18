# bifrost-mcp: a small stdio <-> Streamable HTTP MCP bridge for Bifrost.
#
# The hands repo configures this command for every harness (Claude Code, Codex,
# agy), so the virtual key never lives in the repo and agy does not need header
# env expansion. The key is read from BIFROST_VK or ~/.config/bifrost/vk.env
# (pushed by the host's bifrost-seed service).
{ pkgs, ... }:
let
  bridgeScript = pkgs.writeText "bifrost-mcp.py" ''
    #!/usr/bin/env python3
    """Bridge newline-delimited MCP stdio to Bifrost's Streamable HTTP /mcp."""

    import http.client
    import json
    import os
    import sys
    import threading
    import urllib.parse

    DEFAULT_URL = "http://10.100.0.4:8080/mcp"


    def log(*args):
        if os.environ.get("BIFROST_MCP_DEBUG"):
            print("bifrost-mcp:", *args, file=sys.stderr, flush=True)


    def load_vk():
        vk = (os.environ.get("BIFROST_VK") or os.environ.get("BIFROST_VIRTUAL_KEY") or "").strip()
        if vk:
            return vk
        home = os.path.expanduser("~")
        candidates = [
            os.path.join(home, ".config", "bifrost", "vk.env"),
            "/run/secrets/bifrost-vk.env",
            "/etc/bifrost/vk.env",
        ]
        for path in candidates:
            try:
                with open(path, "r", encoding="utf-8") as fh:
                    for line in fh:
                        line = line.strip()
                        if not line or line.startswith("#"):
                            continue
                        if line.startswith("export "):
                            line = line[7:].strip()
                        key, sep, value = line.partition("=")
                        if sep and key.strip() in ("BIFROST_VK", "BIFROST_VIRTUAL_KEY", "VIRTUAL_KEY"):
                            value = value.strip().strip('"').strip("'")
                            if value:
                                return value
            except OSError:
                continue
        sys.stderr.write("bifrost-mcp: no virtual key found (set BIFROST_VK or write ~/.config/bifrost/vk.env)\n")
        sys.exit(1)


    class Bridge:
        def __init__(self, url, vk):
            parsed = urllib.parse.urlsplit(url)
            if parsed.scheme not in ("http", "https"):
                raise SystemExit(f"bifrost-mcp: unsupported url scheme: {url}")
            self.host = parsed.hostname
            self.port = parsed.port or (443 if parsed.scheme == "https" else 80)
            self.https = parsed.scheme == "https"
            self.path = parsed.path or "/mcp"
            if parsed.query:
                self.path += "?" + parsed.query
            self.vk = vk
            self.session_id = None
            self.protocol_version = None
            self.lock = threading.Lock()
            self.out_lock = threading.Lock()
            self.init_done = threading.Event()

        def emit(self, obj):
            line = json.dumps(obj, separators=(",", ":"), ensure_ascii=False)
            with self.out_lock:
                sys.stdout.write(line + "\n")
                sys.stdout.flush()

        def post(self, payload):
            headers = {
                "Content-Type": "application/json",
                "Accept": "application/json, text/event-stream",
                "x-bf-vk": self.vk,
            }
            with self.lock:
                session_id = self.session_id
                protocol_version = self.protocol_version
            if session_id:
                headers["Mcp-Session-Id"] = session_id
            if protocol_version:
                headers["MCP-Protocol-Version"] = protocol_version
            timeout = float(os.environ.get("BIFROST_MCP_TIMEOUT", "600"))
            conn_cls = http.client.HTTPSConnection if self.https else http.client.HTTPConnection
            conn = conn_cls(self.host, self.port, timeout=timeout)
            try:
                conn.request("POST", self.path, body=payload, headers=headers)
                resp = conn.getresponse()
                return resp.status, resp.getheader("Content-Type") or "", resp.getheaders(), resp.read()
            finally:
                conn.close()

        def handle(self, msg):
            if not isinstance(msg, dict):
                return
            msg_id = msg.get("id")
            method = msg.get("method") or ""
            is_init = method == "initialize"
            try:
                payload = json.dumps(msg, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
                status, ctype, resp_headers, body_bytes = self.post(payload)
                for name, value in resp_headers:
                    if name.lower() == "mcp-session-id" and value:
                        with self.lock:
                            self.session_id = value

                if status in (202, 204) or not body_bytes.strip():
                    if status >= 400:
                        raise RuntimeError(f"HTTP {status} from Bifrost MCP")
                    return

                if status >= 400:
                    parsed = None
                    try:
                        parsed = json.loads(body_bytes.decode("utf-8", "replace"))
                    except ValueError:
                        pass
                    if isinstance(parsed, dict) and ("jsonrpc" in parsed or isinstance(parsed.get("error"), dict)):
                        self.emit_parsed(parsed)
                        return
                    detail = body_bytes.decode("utf-8", "replace").strip()[:500]
                    raise RuntimeError(f"HTTP {status} from Bifrost MCP: {detail}")

                self.forward_body(body_bytes, ctype)
            except Exception as exc:
                log("request failed:", exc)
                if msg_id is not None and not method.startswith("notifications/"):
                    self.emit({
                        "jsonrpc": "2.0",
                        "id": msg_id,
                        "error": {"code": -32000, "message": str(exc)},
                    })
            finally:
                if is_init:
                    self.init_done.set()

        def forward_body(self, body_bytes, ctype):
            text = body_bytes.decode("utf-8", "replace")
            if "text/event-stream" in ctype.lower():
                data_lines = []
                for raw in text.splitlines():
                    if raw == "":
                        if data_lines:
                            self.handle_event("\n".join(data_lines))
                            data_lines = []
                        continue
                    if raw.startswith(":"):
                        continue
                    if raw.startswith("data:"):
                        data_lines.append(raw[5:].lstrip())
                if data_lines:
                    self.handle_event("\n".join(data_lines))
                return
            stripped = text.strip()
            if not stripped:
                return
            try:
                parsed = json.loads(stripped)
            except ValueError:
                log("non-JSON response:", stripped[:500])
                return
            self.emit_parsed(parsed)

        def handle_event(self, data):
            if not data.strip():
                return
            try:
                parsed = json.loads(data)
            except ValueError:
                log("non-JSON SSE event:", data[:500])
                return
            self.emit_parsed(parsed)

        def emit_parsed(self, parsed):
            items = parsed if isinstance(parsed, list) else [parsed]
            for item in items:
                if not isinstance(item, dict):
                    continue
                if item.get("method") == "notifications/initialized":
                    continue
                result = item.get("result")
                if isinstance(result, dict) and "protocolVersion" in result:
                    with self.lock:
                        self.protocol_version = result.get("protocolVersion")
                self.emit(item)


    def main():
        url = os.environ.get("BIFROST_MCP_URL", DEFAULT_URL)
        bridge = Bridge(url, load_vk())
        threads = []
        for raw in sys.stdin:
            line = raw.strip()
            if not line:
                continue
            try:
                msg = json.loads(line)
            except ValueError:
                log("ignoring non-JSON stdin line")
                continue
            method = msg.get("method") if isinstance(msg, dict) else None
            if method != "initialize":
                bridge.init_done.wait(timeout=30)
            thread = threading.Thread(target=bridge.handle, args=(msg,), daemon=True)
            thread.start()
            threads.append(thread)
            threads = [t for t in threads if t.is_alive()]
        for thread in threads:
            thread.join(timeout=5)


    if __name__ == "__main__":
        main()
  '';

  bifrost-mcp = pkgs.writeShellApplication {
    name = "bifrost-mcp";
    runtimeInputs = [ pkgs.python3 pkgs.coreutils ];
    text = ''
      exec ${pkgs.python3}/bin/python3 -I ${bridgeScript} "$@"
    '';
  };
in
{
  home.packages = [ bifrost-mcp ];
}
