# Manual g1 Network Access

g1 has two independent remote-access paths:

- A reverse SSH tunnel to `hub.yjpark.org`, reachable on hub port `22026`.
  This can provide access before a full NixOS switch.
- The Headscale mesh at `g1.yjpark.headscale`. This is the preferred long-term
  path once `tailscaled` and the firewall configuration are active.

Keep any existing console or LAN session open until at least one new path has
been tested successfully.

## 1. Reverse SSH through hub

The tunnel forwards hub's `127.0.0.1:22026` to g1's `127.0.0.1:22`.
The persistent configuration lives in `mixins/nixos/services/ssh-reverse-hub.nix`.

### 1.1. Authorize g1 on hub

On g1, ensure SSH is running and print its **public** host key:

```bash
sudo systemctl enable --now sshd
sudo cat /etc/ssh/ssh_host_ed25519_key.pub
```

If the key does not exist, generate the host keys and restart SSH:

```bash
sudo ssh-keygen -A
sudo systemctl restart sshd
sudo cat /etc/ssh/ssh_host_ed25519_key.pub
```

The hub must trust this key before either manual SSH or autossh can connect.
At the time this runbook was written, g1 was still absent from hub's `tunnel`
authorized keys (`nixos/hosts/hub.yjpark.org/host.nix`). Without this step,
the tunnel fails with `Permission denied`.

In the flakes checkout, make these one-time hub configuration changes:

1. Add g1's public host key to
   `users.users.tunnel.openssh.authorizedKeys.keys`.
2. Add `programs.ssh.knownHosts.g1.publicKey` with the same public key.
3. Add this block under `programs.ssh.extraConfig`:

   ```sshconfig
   Host g1
     HostName 127.0.0.1
     HostKeyAlias g1
     Port 22026
     User yjpark
   ```

Deploy hub from a machine with its deployment access:

```bash
mise run update-hub
```

This hub-side authorization is required even when the g1-side tunnel is
started manually.

### 1.2. Start a temporary tunnel without autossh

Use this when g1 has not switched to the configuration that installs autossh.
First check that the persistent service is not already using the forwarding
port:

```bash
systemctl is-active ssh-reverse-hub || true
```

Do not start a second tunnel if that service is active.

The manual connection uses strict host-key checking. Add hub's pinned public
key to root's known-hosts file on g1:

```bash
sudo install -d -m 700 /root/.ssh
echo 'hub.yjpark.org ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMvzj3BZ1UggfjzJdt0dj10d4nH8o4w4pdQlQpniqtZ+' |
  sudo tee -a /root/.ssh/known_hosts >/dev/null
```

Start the tunnel in a dedicated terminal or tmux session:

```bash
sudo ssh -N \
  -i /etc/ssh/ssh_host_ed25519_key \
  -R 127.0.0.1:22026:127.0.0.1:22 \
  -o ExitOnForwardFailure=yes \
  -o ServerAliveInterval=30 \
  -o ServerAliveCountMax=3 \
  -o IdentitiesOnly=yes \
  -o PreferredAuthentications=publickey \
  -o StrictHostKeyChecking=yes \
  -o UserKnownHostsFile=/root/.ssh/known_hosts \
  tunnel@hub.yjpark.org
```

This command stays in the foreground and does not reconnect automatically.
`ExitOnForwardFailure=yes` makes an occupied or unauthorized remote port fail
immediately instead of leaving a seemingly healthy SSH process.

Test access directly on hub:

```bash
ssh g1
```

Or connect from another machine by using hub as the SSH jump host:

```bash
ssh -J yjpark@hub.yjpark.org -p 22026 yjpark@127.0.0.1
```

### 1.3. Enable the persistent autossh service

The full g1 NixOS configuration starts autossh with the same host key, remote
port, keepalives, and strict host-key checking. After `mise run _switch-host`,
stop the temporary foreground tunnel with Ctrl-C and verify the persistent
service:

```bash
systemctl status ssh-reverse-hub --no-pager
```

On hub, verify the forwarded port and login again:

```bash
ss -tlnp | grep ':22026'
ssh g1
```

The persistent service restarts autossh after failures; the temporary manual
SSH command does not.

## 2. Headscale mesh access

The normal NixOS activation enables `tailscaled` and authenticates it with the
SOPS bootstrap key (`packs/nixos/host/tailscale.nix`). After a switch, first
check whether g1 has already enrolled:

```bash
systemctl status tailscaled --no-pager
sudo tailscale status
```

If `tailscaled` is running but g1 is not connected, create a single-use
pre-authentication key from a machine that can already reach hub:

```bash
ssh root@hub.yjpark.headscale \
  'headscale preauthkeys create --user 1 --expiration 24h'
```

Copy the printed key to g1 securely. Do not write it into the repository or
other documentation. Then enroll g1 explicitly:

```bash
sudo tailscale up \
  --login-server=https://headscale.yjpark.org \
  --auth-key='<preauth-key>' \
  --hostname=g1 \
  --accept-dns=true
```

Verify the mesh connection on g1:

```bash
sudo tailscale status
tailscale netcheck
tailscale ping hub
tailscale ping edger
```

From another mesh host, verify DNS and remote SSH access:

```bash
getent hosts g1.yjpark.headscale
ssh yjpark@g1.yjpark.headscale
```

Manual enrollment does not replace the rest of the NixOS configuration. If
`tailscaled` is absent, perform the system build and switch first. The switched
configuration also opens the Tailscale firewall port and trusts `tailscale0`;
without those settings, mesh enrollment may succeed while SSH remains blocked.

## 3. Operational checks

After both paths are available, test them independently:

```bash
# Reverse SSH path, run on hub
ssh g1

# Headscale path, run on any mesh peer
ssh yjpark@g1.yjpark.headscale
```

Use the reverse tunnel when Headscale, DERP, or MagicDNS is unavailable. Use
Headscale for normal peer-to-peer access. When changing either service, keep
the other path or a local console available until the replacement connection
has been verified.
