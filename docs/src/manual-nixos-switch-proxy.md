# Manual NixOS Switch with Proxy

Use this procedure when a NixOS switch cannot download GitHub flake inputs or
binary-cache paths, especially on hosts behind the CN firewall such as `g1`.
Both the shell and `nix-daemon` may need a proxy:

- The shell's Nix client fetches flake inputs from GitHub.
- `nix-daemon` fetches binary caches and builds derivations.

The daemon proxy is deliberately managed imperatively rather than through the
NixOS configuration (`mixins/nixos/cn/proxy-env.nix`). Rebuilding alone
therefore does not repair a missing or stale daemon proxy.

## 1. Check for active work

Connect to the host and check for users, agents, and builds before restarting
`nix-daemon` or switching the system:

```bash
ssh g1
cd ~/agents/flakes

who
loginctl list-sessions
pgrep -af 'kimi|claude|codex|opencode|nixos-rebuild|nix build|home-manager'

sudo nix-env -p /nix/var/nix/profiles/system --list-generations | tail -n 10
df -h /
```

The generation list shows when the host last switched. Wait for active builds
to finish: `sync-proxy_nix-daemon` restarts `nix-daemon`, which can disrupt
running Nix builds. A NixOS switch can also restart services used by agents.

## 2. Verify the local proxy

Check that mihomo is running and that it can reach GitHub:

```bash
systemctl is-active mihomo

curl --noproxy '' -x http://127.0.0.1:21102 \
  -I -L --max-time 30 https://github.com/
```

A successful request should end with an HTTP response such as `200`, `301`, or
`302`. `--noproxy ''` disables proxy bypass rules for this test, forcing the
request through the specified local proxy.

If the proxy accepts the connection but TLS fails with an unexpected EOF,
check whether mihomo selected an informational subscription entry rather than
an actual proxy server:

```bash
curl --noproxy '*' -s http://127.0.0.1:21109/proxies/Shadowsocks |
  jq '{selected: .now, available: .all}'
```

Select a real node through the dashboard at
`http://127.0.0.1:21109/ui/`, or use the controller API. Replace the example
name with a working node from `available`:

```bash
curl --noproxy '*' \
  -X PUT -H 'Content-Type: application/json' \
  -d '{"name":"美国-PRO-US2-流量倍率:1"}' \
  http://127.0.0.1:21109/proxies/Shadowsocks
```

Repeat the GitHub request after changing the selected node.

## 3. Apply the proxy to the shell and daemon

From fish, run:

```fish
set-proxy-clash
sync-proxy_nix-daemon
show-proxy_nix-daemon
```

If the helper command is unavailable, invoke it from the repository:

```bash
bash packs/home/host/common/scripts/nix/sync-proxy_nix-daemon.bash
```

The helper writes
`/run/systemd/system/nix-daemon.service.d/override.conf` and restarts the
daemon. This temporary override outranks the system configuration and
disappears on reboot.

Set the shell proxy before any required `git pull` as well as before Nix
commands. If the working tree needs updating, check it first:

```bash
git status --short
```

## 4. Build before switching

Build the configuration for the current host:

```bash
mise run build-host
```

If the build succeeds, the simplest switch command is:

```bash
mise run _switch-host
```

For a step-by-step equivalent that activates the already-built `result`
without evaluating the flake again, run these commands in `bash`:

```bash
SYSTEM_PATH=$(readlink -f result)
sudo nix-env -p /nix/var/nix/profiles/system --set "$SYSTEM_PATH"
sudo "$SYSTEM_PATH/bin/switch-to-configuration" switch
rm result
```

Do not run the activation commands if `mise run build-host` failed. After a
successful switch, confirm the new generation:

```bash
sudo nix-env -p /nix/var/nix/profiles/system --list-generations | tail -n 10
```

Leave the daemon override in place while further downloads are needed. After
all builds have finished, `reset-proxy_nix-daemon` removes the override and
returns the daemon to direct fetching; rebooting has the same effect.

## 5. Set up remote network access

For manual Headscale enrollment and the reverse-SSH/autossh fallback through
hub, see [Manual g1 Network Access](g1-network-access.md).

## 6. Reclaim disk space if needed

A full root filesystem can make an otherwise successful build fail with `No
space left on device`. Start by deleting only unreferenced Nix paths:

```bash
df -h /
nix-collect-garbage --dry-run
nix-collect-garbage
```

To remove system generations older than 30 days and then reclaim their paths:

```bash
sudo nix-env -p /nix/var/nix/profiles/system --delete-generations 30d
sudo nix-collect-garbage
```

The current generation is retained. To discard every rollback generation
except the current one, use `--delete-generations old` instead. Do this only
when those rollback points are no longer needed.

Do not start a second garbage collection while another GC or important build
is still running.
