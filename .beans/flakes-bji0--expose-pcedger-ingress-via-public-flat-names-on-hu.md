---
# flakes-bji0
title: Expose pc/edger ingress via public flat names on hub.yjpark.org
status: todo
type: task
priority: normal
created_at: 2026-12-01T09:27:21Z
updated_at: 2026-12-01T09:27:21Z
parent: flakes-xv5g
---

Design settled, no code changed yet. Keep ZeroTier and the private canonical names; add one-level public aliases through the VPS, with the public Host preserved end to end.

## State

- Decision: keep ZT; do not migrate the private plane.
- Public names: `<host>-<canonical>.<domain>`, e.g. `pc-hub.yjpark.org`, `pc-vm.yjpark.org`, `pc-yolo-8080.yjpark.org`, and the `edger-*` equivalents.
- Public Host is preserved through the VPS; the home Caddy matches both host forms. No Host rewrite.
- Transport for now: autossh `-R` (pc `21080`, edger `21081` → local `127.0.0.1:80`). frp deferred.
- Auth deferred. Do not expose sensitive services until a gate exists; planned Tinyauth + Pocket ID (passkeys, GitHub fallback) or Cloudflare Access if proxied.
- Next action: implement the plan below in `/home/yj/agents/flakes`, then validate from off-ZT.

## Mapping

| Private (ZeroTier, unchanged) | Public (new, via VPS) |
|---|---|
| `hub.pc.yjpark.org` | `pc-hub.yjpark.org` |
| `vm.pc.yjpark.org` | `pc-vm.yjpark.org` |
| `yolo-8080.pc.yjpark.org` | `pc-yolo-8080.yjpark.org` |
| `hub.edger.yjpark.org` | `edger-hub.yjpark.org` |
| `yolo-8080.edger.yjpark.org` | `edger-yolo-8080.yjpark.org` |

One level is deliberate: `*.yjpark.org` is covered by Cloudflare Universal SSL, so public names can later be proxied/Access-protected without buying ACM.

## Architecture

```text
browser → https://pc-yolo-8080.yjpark.org
        → DNS *.yjpark.org → hub VPS (DNS-only)
        → VPS Caddy: wildcard TLS (*.yjpark.org, DNS-01)
           match ^pc-(?P<rest>...)\.yjpark\.org$ → reverse_proxy 127.0.0.1:21080
           Host preserved
        → SSH remote forward (autossh) on pc
        → 127.0.0.1:80 on pc (home Caddy, plain HTTP)
           public-alias block http://*.yjpark.org
           match ^pc-yolo-(?P<port>\d+)\.yjpark\.org$
        → 10.100.0.100:<port> (container)
```

Private path untouched:

```text
browser on ZT → https://yolo-8080.pc.yjpark.org (A → 172.22.1.9)
              → pc Caddy *.pc.yjpark.org (LE wildcard, DNS-01)
              → container
```

## Changes

### 1. `nixos/hosts/hub.yjpark.org/kudo-hub.nix`

Add a Caddy build with the Cloudflare DNS plugin and the public-alias wildcard
vhost next to `hub.yjpark.org`:

```nix
let
  caddyWithCloudflare = pkgs.caddy.withPlugins {
    plugins = [ "github.com/caddy-dns/cloudflare@v0.2.3" ];
    # reuse the hash from
    # mixins/nixos/services/incus-ingress/default.nix
    hash = "sha256-bL1cpMvDogD/pdVxGA8CAMEXazWpFDBiGBxG83SmXLA=";
  };
in
{
  services.caddy = {
    enable = true;
    package = caddyWithCloudflare;

    virtualHosts."hub.yjpark.org".extraConfig = ''
      reverse_proxy 127.0.0.1:15401
    '';

    virtualHosts."*.yjpark.org".extraConfig = ''
      tls {
        dns cloudflare {env.CLOUDFLARE_API_TOKEN}
      }

      # pc-<name>.yjpark.org -> pc's SSH tunnel (Host preserved)
      @pcpub vars_regexp pcpub {http.request.host} ^pc-(?P<rest>[a-z0-9_-]+)\.yjpark\.org$
      handle @pcpub {
        reverse_proxy 127.0.0.1:21080 {
          header_up Host {http.request.host}
        }
      }

      # edger-<name>.yjpark.org -> edger's SSH tunnel (Host preserved)
      @edgerpub vars_regexp edgerpub {http.request.host} ^edger-(?P<rest>[a-z0-9_-]+)\.yjpark\.org$
      handle @edgerpub {
        reverse_proxy 127.0.0.1:21081 {
          header_up Host {http.request.host}
        }
      }

      handle {
        respond "Unknown public name" 404
      }
    '';
  };

  sops.secrets."cloudflare-caddy-env" = {
    sopsFile = ./secrets/cloudflare-caddy.txt;
    format = "binary";
    owner = "caddy";
  };
  systemd.services.caddy.serviceConfig.EnvironmentFile =
    config.sops.secrets."cloudflare-caddy-env".path;
}
```

Notes:
- `hub.yjpark.org` is more specific than `*.yjpark.org`; the specific vhost wins. If Caddy overlaps annoyingly, move the hub route into the wildcard block as `@hub host hub.yjpark.org` before the public matchers.
- The Cloudflare token needs `Zone:DNS:Edit` on `yjpark.org`. The VPS decrypts with its SSH host key, so re-encrypt `cloudflare-caddy.txt` for the VPS or add its host key as a recipient.
- No new firewall ports; 80/443 are already open.

### 2. `mixins/nixos/services/ssh-reverse-hub.nix`

Add one HTTP forward per host; existing SSH forward ports stay:

```nix
let
  sshPorts = { pc = 22022; edger = 22023; };
  httpPorts = { pc = 21080; edger = 21081; };
  sshPort = sshPorts.${config.networking.hostName};
  httpPort = httpPorts.${config.networking.hostName};
in
{
  # ExecStart gains:
  #   -R 127.0.0.1:${toString httpPort}:127.0.0.1:80
}
```

The VPS sshd already has `Match User tunnel AllowTcpForwarding remote`,
`PermitTTY no`, etc. If `permitlisten` is ever added to the tunnel keys, list
both ports.

### 3. `mixins/nixos/services/incus-ingress/default.nix`

Core change. Refactor `hubBlock`, `serviceBlocks`, and `containerBlocks` into
functions of the host form, then emit the routes twice:

- Private (unchanged): `hub.${zone}`, `<name>.${zone}`, `^<container>-(?P<port>\d+)\.${zone}$`.
- Public: `${host}-hub.${cfg.domain}`, `${host}-<name>.${cfg.domain}`, `^${host}-<container>-(?P<port>\d+)\.${cfg.domain}$`.

Add a third site block:

```caddyfile
http://*.yjpark.org {
  # public aliases arrive here over the tunnel; TLS ends at the VPS.
  # Requests are plain HTTP on port 80 with the public Host preserved.
  ...generated public routes...
  handle { respond "Unknown public name" 404 }
}
```

Why it works: Caddy's `*.yjpark.org` matches exactly one label, so it catches
`pc-hub.yjpark.org` and `pc-yolo-8080.yjpark.org` but **not**
`yolo-8080.pc.yjpark.org`. The existing `http://*.pc.yjpark.org` block remains
the private owner of the two-level names.

The public container matcher reuses the same upstream and `stripFrameHeaders`:

```caddyfile
@pub-yolo vars_regexp pub-yolo {http.request.host} ^pc-yolo-(?P<port>\d+)\.yjpark\.org$
handle @pub-yolo {
  reverse_proxy 10.100.0.100:{re.pub-yolo.port} {
    header_down -X-Frame-Options
    header_down -Content-Security-Policy
    header_down -Content-Security-Policy-Report-Only
  }
}
```

The public hub block must route `/api/*` to `127.0.0.1:9998` and the rest to
`hubSite`, exactly like the private hub block. The hub API call is same-origin,
so `/api/containers` works from `pc-hub.yjpark.org` once the matcher exists.

Unchanged: the `http://127.0.0.1:15401` → `https://hub.yjpark.org` relay block.

### 4. `mixins/nixos/services/incus-ingress/hub-index.html`

When loaded from a public alias (`pc-hub.yjpark.org`), the page must emit
public links:

```js
var publicMode = location.hostname.indexOf(links.host + "-") === 0;
var pubHost = function(name) { return links.host + "-" + name + "." + links.domain; };

// containers
url: "https://" + pubHost(name + "-" + p.port) + "/";

// services (needs path in links.json)
url: "https://" + pubHost(s.name) + s.path;

// other sites
url: "https://" + s.name + "-hub." + links.domain + "/";
```

`links.json` currently omits `path` for services. Add `path = s.path;` in the
`services` mapping in `default.nix`. Adjust the `detail` text to show the public
name in public mode.

Direct URLs work without this JS change; only the public hub page's links are
wrong until it is done.

## DNS / TLS

- Create `*.yjpark.org` A → the VPS public IP, **DNS-only** (grey).
  - Caddy's wildcard cert covers one label, exactly the public names.
  - Existing specific records win over the wildcard: `hub.yjpark.org`,
    `pc.yjpark.org`, `edger.yjpark.org`, `hub_pc`, `ssh_pc`, etc. Keep them.
  - `*.yjpark.org` does not match `yolo-8080.pc.yjpark.org` (two labels), so the
    existing `*.pc.yjpark.org` / `*.edger.yjpark.org` records are untouched and
    stay on ZT.
  - Unknown one-level names resolving to the VPS get a Caddy 404.
- VPS Caddy obtains `*.yjpark.org` via DNS-01 with the Cloudflare token.
- Home public aliases are plain HTTP over the tunnel; no new home certs.
- Optional later: if public names are proxied (orange), Universal SSL covers
  them because they are one level, so Cloudflare Access can protect the
  wildcard without ACM. Origin stays Caddy with its LE wildcard cert, Full
  (strict). Specific private records can remain grey.

Alternative if the broad `*.yjpark.org` wildcard is unwanted: use
`*.pub.yjpark.org` → VPS and public names
`<host>-<canonical>.pub.yjpark.org`. Same logic, cleaner isolation, longer URLs.

## Validation (from a phone hotspot / off-ZT)

- [ ] `dig +short pc-hub.yjpark.org` → VPS public IP
- [ ] `curl -sI https://pc-hub.yjpark.org/` → 200 (or auth redirect later)
- [ ] `curl -s https://pc-hub.yjpark.org/api/containers | jq .`
- [ ] `curl -sI https://pc-vm.yjpark.org/vmui/`
- [ ] `curl -sI https://pc-yolo-8080.yjpark.org/`
- [ ] An app redirect/Location uses the public name, not the private canonical
      (proves Host preservation)
- [ ] Same checks for `edger-*`
- [ ] VPS: `ss -ltnp | grep -E '21080|21081'`
- [ ] pc/edger: `systemctl status ssh-reverse-hub`
- [ ] ZT still works: `curl -k -sI https://hub.pc.yjpark.org/`,
      `incus remote list`, monitoring UIs

## Risks / caveats

- **No auth yet.** Once DNS and tunnels are live, every public alias is open.
  Start with non-sensitive names or add Tinyauth `forward_auth` in the same
  change.
- **Broad DNS wildcard.** `*.yjpark.org` catches any unlisted one-level name.
  Exact records protect known names; unknown names 404 at the VPS.
- **Site overlap.** `*.yjpark.org` overlaps `hub.yjpark.org`; specific vhost
  wins. Verify with `caddy validate`/logs.
- **App base URLs.** Host preservation fixes Host-derived links, not explicit
  config (Grafana `root_url`, searxng `base_url`, etc.). Audit published apps.
- **Home Caddy binds `http://*.yjpark.org` on port 80.** Reachable from LAN/ZT
  too, but only routes public aliases.
- **Cloudflare token.** DNS:Edit scope; re-encrypt for the VPS host key. Plugin
  hash must match the nixpkgs revision.
- **Keep incus on ZT.** Do not move `pc.yjpark.org:8443` /
  `edger.yjpark.org:8443`.
- **Hub WSS.** Do not put a public auth gate on `hub.yjpark.org`; kudo clients
  use Ed25519 / service tokens.

## Deferred

- Auth gate: Tinyauth + Pocket ID (passkeys) with GitHub fallback, or
  Cloudflare Access if proxied. Insert `forward_auth` in the VPS public
  handles; one session cookie on `.yjpark.org`.
- frp: only if UDP / runtime proxies / metrics become necessary.
- ZeroTier → WireGuard private plane: not now. Private names stay canonical.
- Public exposure of incus/monitoring: keep private on ZT.

## References

- `.beans/flakes-xv5g--reach-pc-ingress-services-without-zerotier.md` — parent design bean
- `nixos/hosts/hub.yjpark.org/kudo-hub.nix` — VPS Caddy + kudo hub
- `mixins/nixos/services/ssh-reverse-hub.nix` — autossh
- `mixins/nixos/services/incus-ingress/default.nix` — route generation
- `mixins/nixos/services/incus-ingress/hub-index.html` — link construction
- `packs/nixos/host/ingress.nix` — ingress options
- `mixins/nixos/host/zerotier/*` — keep as-is
- Private IPs: pc `172.22.1.9`, edger `172.22.1.2`; firewalld trusts `172.22.0.0/16`
