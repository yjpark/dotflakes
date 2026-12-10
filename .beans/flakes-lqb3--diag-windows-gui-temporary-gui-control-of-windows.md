---
# flakes-lqb3
title: 'diag-windows-gui: temporary GUI control of Windows targets'
status: todo
type: feature
priority: low
created_at: 2026-12-10T15:45:22Z
updated_at: 2026-12-10T15:45:22Z
---

Extend the temporary-access model (flakes-huje) to let an agent container drive a Windows desktop GUI, using RDP/VNC over the bridge-local proxy plus Windows UI Automation for accessibility-driven control. Best implemented after diag-android (flakes-p177) and Windows SSH target support (flakes-5s7l).

## Design
1. Transport: reuse the TTL-bound systemd socket proxy on 10.100.0.1:<port> -> <windows-ip>:3389 (RDP, default) or :5900 (VNC). RDP uses a single TCP port for basic sessions, so systemd-socket-proxyd works unchanged.
2. Isolated credentials: rather than lending YJ's Windows password, create a temporary local Windows user (e.g. diag-agent) with a random one-time password via PowerShell over SSH (flakes-5s7l) or WinRM, grant RDP logon rights, and delete the user on revoke/expire (deleting/disabling the user also terminates its session).
3. Headless container control:
   - Screenshots + input: xvfb-run + xfreerdp with screenshot capture, or VNC + vncdotool (pure Python, headless-friendly PNG capture and mouse/keyboard events).
   - Accessibility tree: run PowerShell UIAutomationClient (System.Windows.Automation) over SSH/WinRM to enumerate windows/controls (Name, ControlType, BoundingRectangle) and invoke buttons/set values; verify actions with screenshots.
4. TTL & audit: same transient systemd timer cleanup; log grant lifecycle for kudo-console integration (flakes-wm7z), where a noVNC / live view can sit beside the approve/revoke button.

- [ ] Choose default backend (RDP + temporary local user; optional VNC) and spec container tooling (xvfb/freerdp or vncdotool)
- [ ] Implement host command for temp Windows user lifecycle + bridge proxy + TTL
- [ ] Add container screenshot/input + PowerShell UI Automation helpers
- [ ] Live test on a Windows 10/11 machine (grant, screenshot, UI interaction, revoke)

Relates to [[diag-ssh-support-windows-openssh-targets]] (flakes-5s7l), [[diag-android-temporary-agent-control-of-android]] (flakes-p177), and [[integrate-grant-based-host-diagnosis-and-temporary]] (flakes-wm7z).
