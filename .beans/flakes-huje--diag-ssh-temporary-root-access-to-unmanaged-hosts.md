---
# flakes-huje
title: 'diag-ssh: temporary root access to unmanaged hosts'
status: in-progress
type: feature
priority: normal
created_at: 2026-12-10T14:23:23Z
updated_at: 2026-12-10T14:23:56Z
---

Host-only operator command (like diag-grant) that lets an agent container temporarily SSH into an arbitrary unmanaged host (e.g. a fresh VPS on a public IP) with full root access — no headscale enrollment, no per-host flake edits, nothing left behind after expiry/revoke.

## State
_as of 2026-12-10 22:40 CST · claude-code_
state:       active
where:       Implemented diag-ssh (allow/list/revoke/expire), diag-ssh@ socket proxy template, incus firewall pool 22220-22229, and container ssh includes; unit tests + edger/p2 eval pass.
next_action: Live test on edger against a throwaway VPS · who: YJ (switch edger + supply VPS) / agent
established: Container→host-mesh hairpin fails (firewalld bridge input); 10.0.0.0/8 bypasses container egress-proxy so 10.100.0.1:<port> is reachable once incus zone opens it.
  - Home-manager ~/.ssh/config is a store symlink; packs/home/container/ssh.nix adds programs.ssh.includes = [ "~/.ssh/config.d/*.conf" ].
  - Expiry timer must NOT stop its own transient .service (would kill cleanup); it only stops the .timer, and --collect reaps the service.
  - New files must be git-added before nix eval sees them in the flake tree.
open:        Live VPS test pending a throwaway target from YJ; pc/other hosts need pull+switch when convenient.
read-next:   ## Design (approved) below

## Design (approved)

YJ runs diag-ssh ON the host (edger/pc). The container never sees YJ's real SSH keys; it receives only a short-lived ephemeral keypair and a pinned SSH config entry pointing at a bridge-local TCP proxy on edger.

### Operator UX (host-only)
- sudo diag-ssh <user>@<ip>[:port] [duration]   (default 1h, same duration syntax as diag-grant; 'allow' verb optional)
- diag-ssh list
- sudo diag-ssh revoke <user>@<ip>

### Flow on 'allow'
1. Generate an ephemeral ed25519 keypair in /run/diag-ssh/<id>/ (0700 root:root, tmpfs).
2. Verify existing access from the host: try BatchMode=yes with the user's normal ssh/agent first; if key auth fails, prompt interactively for the password (never log or store it) to install the ephemeral public key into <user>@<ip>:~/.ssh/authorized_keys with a unique marker comment 'diag-ssh:<id>' (ensure .ssh 0700, authorized_keys 0600).
3. Pin the target's real SSH host key fingerprint at grant time.
4. Allocate a free port from a small pool (TCP 22220-22229) and start a transient systemd unit running systemd's built-in systemd-socket-proxyd bound to 10.100.0.1:<port> -> <ip>:22 (incus bridge only, never public interfaces; avoids the container's clash/egress-proxy port-22 mangling since 10.0.0.0/8 bypasses egress-proxy).
5. Push into running agent containers (yolo): ephemeral private key at ~/.ssh/diag-<id> (uid 1000, 0600) and ~/.ssh/config.d/diag-<id>.conf containing Host <ip>, HostName 10.100.0.1, Port <port>, User <user>, IdentityFile ~/.ssh/diag-<id>, IdentitiesOnly yes, and a pinned UserKnownHostsFile for [10.100.0.1]:<port>. Inside the container the agent simply runs: ssh root@<ip>.
6. Record grant metadata in /run/diag-ssh/<id>/ and schedule expiry via a transient systemd timer (systemd-run --on-active=<secs> ... diag-ssh expire <id>).

### Flow on 'revoke' / 'expire'
1. Connect to the target (using the ephemeral key, falling back to host credentials) and remove only the authorized_keys line tagged 'diag-ssh:<id>'.
2. Stop the transient socket-proxy unit and expiry timer.
3. Remove the ephemeral key and ssh_config drop-in from the container(s).
4. Delete /run/diag-ssh/<id>/.

## Implementation notes
- Lives in mixins/nixos/services/diag-grants/ (e.g. diag-ssh.bash + systemd/tmpfiles setup), shipped in environment.systemPackages alongside diag-grant.
- Open TCP 22220-22229 on the incus firewalld zone (packs/nixos/host/incus.nix) so containers can reach 10.100.0.1:<port>.
- Container SSH: home-manager's programs.ssh writes ~/.ssh/config as a store symlink, so add programs.ssh.includes = [ "~/.ssh/config.d/*.conf" ] to the container home pack so pushed drop-ins are picked up without rebuilding the container.
- Reboot safety: /run/diag-ssh is tmpfs and transient units vanish on reboot, so host tunnels/keys are wiped; any leftover tagged pubkey on a target is inert without the private key (document the marker comment).
- Host-only authorization: no container-callable allow/revoke command; agents only see an injected SSH config.

- [x] Implement diag-ssh allow/list/revoke/expire + transient systemd proxy/timer
- [x] Open bridge port pool in host firewall; add programs.ssh.includes to container pack
- [x] Unit-test key cleanup / port allocation; eval-check hosts
- [ ] Live test against a throwaway VPS (grant, container root ssh, revoke, TTL expiry)

Relates to [[design-grant-based-host-diagnosis-for-agent-contai]] (flakes-uo8k) and flakes-e1e7.
