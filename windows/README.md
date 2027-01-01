# Windows hosts (`.flakes/windows/`)

Minimal, native-only declarative Windows management — no VMs or WSL, only native apps via `winget configure` (DSC v3) and AutoHotkey v2.

## Hosts

- **`kaze`** (風, "wind") — Lenovo ThinkPad X1 ([hosts/kaze.dsc.yaml](hosts/kaze.dsc.yaml), bean `flakes-ezzc`).

## 0. Fresh Windows quick bootstrap (1-liner)

On a brand-new Windows 11 install, open an **elevated PowerShell** and run:

```powershell
irm https://raw.githubusercontent.com/yjpark/dotflakes/main/windows/bootstrap.ps1 | iex
```

This installs Git for Windows, enables OpenSSH Server with Git Bash as `DefaultShell`, disables the `Match Group administrators` override in `sshd_config`, and prints the exact `sudo diag-grant <user>@<lan-ip> 2h` command so you can hand the rest of the setup (cloning `dotflakes`, `winget configure`, cleanup, `keys.ahk`, Tailscale) to an agent over SSH.

## 1. Takeover & cleanup (one-time on existing machine)

Run in an **elevated PowerShell** window:

```powershell
# Rename host to match codename (takes effect after reboot)
Rename-Computer -NewName kaze

# Audit currently installed apps; remove anything obsolete with `winget uninstall <id>`
winget list

# Delete WSL instances and their virtual disks
wsl --list --verbose
# wsl --unregister <DistroName>

# Optional: disable WSL / VM Windows features completely
dism /online /disable-feature /featurename:Microsoft-Windows-Subsystem-Linux /norestart
dism /online /disable-feature /featurename:VirtualMachinePlatform /norestart
```

Optional legacy cleanup tools (install temporarily or run once):
- **WizTree** (`winget install AntibodySoftware.WizTree`) — find orphaned `.vhdx` files, old toolchains, and large `AppData` caches.
- **Bulk Crap Uninstaller** (`winget install Klocman.BulkCrapUninstaller`) — strip stubborn legacy installers and leftover registry/AppData clutter.
- **Windows Storage Cleanup** — *Settings → System → Storage → Cleanup recommendations*.
- **Startup apps** — clean up *Task Manager → Startup apps* and `Win+R` → `shell:startup`.

## 2. Apply declarative packages

`winget configure` is idempotent and adopts apps that are already installed:

```powershell
winget configure -f windows/hosts/kaze.dsc.yaml
# Or directly if Microsoft.DSC/Include isn't enabled yet:
winget configure -f windows/common.dsc.yaml
```

> Requires WinGet v1.11+ (`winget --version`). Update via Microsoft Store (*App Installer*) if older.

## 3. AutoHotkey v2 shortcuts

[keys.ahk](keys.ahk) provides `Ctrl+Tab` → Task View, `Ctrl+Alt+<key>` quick switcher, and `Shift+Ctrl+Alt+r` live reload.

To start it automatically on login, create a shortcut to `keys.ahk` in `shell:startup`:

```powershell
$ws = New-Object -ComObject WScript.Shell
$sc = $ws.CreateShortcut("$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Startup\keys.lnk")
$sc.TargetPath = (Resolve-Path ".\windows\keys.ahk").Path
$sc.Save()
```

*(Note: verify executable paths in `keys.ahk` for Antigravity / Gemini / Zed after first install if any app installs to `Program Files` instead of `%LOCALAPPDATA%\Programs`.)*

## 4. OpenSSH + `diag-grant` compatibility

To let `sudo diag-grant <user>@kaze 1h` work from Linux hosts without modifying `diag-ssh.bash`, configure Windows OpenSSH in an **elevated PowerShell**:

```powershell
# 1. Install and start OpenSSH Server
Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0
Start-Service sshd
Set-Service -Name sshd -StartupType Automatic

# 2. Set Git Bash as default SSH shell so POSIX commands in diag-ssh.bash work
New-ItemProperty -Path "HKLM:\SOFTWARE\OpenSSH" -Name DefaultShell `
  -Value "C:\Program Files\Git\bin\bash.exe" -PropertyType String -Force

# 3. Use Windows native OpenSSH for outbound git too (optional, shares Windows ssh-agent)
git config --global core.sshCommand C:/Windows/System32/OpenSSH/ssh.exe
```

Then edit `C:\ProgramData\ssh\sshd_config` (as Administrator) and **comment out** the last two lines so admin users read `~/.ssh/authorized_keys` instead of `administrators_authorized_keys`:

```text
# Match Group administrators
#        AuthorizedKeysFile __PROGRAMDATA__/ssh/administrators_authorized_keys
```

Restart the service:

```powershell
Restart-Service sshd
```

Enroll Tailscale into Headscale (`kaze.yjpark.headscale`), then test from a NixOS host:

```bash
sudo diag-grant <windows-user>@kaze 1h
```
