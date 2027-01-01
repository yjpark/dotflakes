#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Minimal fresh-Windows bootstrap for .flakes / diag-grant takeover.

.DESCRIPTION
    Run once in an elevated PowerShell on a fresh Windows 11 machine:
        irm https://raw.githubusercontent.com/yjpark/dotflakes/main/windows/bootstrap.ps1 | iex

    Installs Git for Windows, enables OpenSSH Server with Git Bash as the
    default shell, and disables the `Match Group administrators` override in
    sshd_config so standard `~/.ssh/authorized_keys` works with `diag-grant`.
#>

$ErrorActionPreference = "Stop"

Write-Host "==> [1/4] Ensuring Git for Windows is installed..." -ForegroundColor Cyan
$gitBash = "C:\Program Files\Git\bin\bash.exe"
if (-not (Test-Path $gitBash)) {
    winget install --id Git.Git -e --source winget `
        --accept-source-agreements --accept-package-agreements
} else {
    Write-Host "    Git Bash already present at $gitBash"
}

Write-Host "==> [2/4] Ensuring OpenSSH Server is installed and running..." -ForegroundColor Cyan
$sshCap = Get-WindowsCapability -Online | Where-Object Name -like "OpenSSH.Server*"
if ($sshCap.State -ne "Installed") {
    Add-WindowsCapability -Online -Name $sshCap.Name | Out-Null
}
Set-Service -Name sshd -StartupType Automatic
Start-Service sshd

if (-not (Get-NetFirewallRule -Name "OpenSSH-Server-In-TCP" -ErrorAction SilentlyContinue)) {
    New-NetFirewallRule -Name "OpenSSH-Server-In-TCP" -DisplayName "OpenSSH Server (sshd)" `
        -Enabled True -Direction Inbound -Protocol TCP -Action Allow -LocalPort 22 | Out-Null
}

Write-Host "==> [3/4] Setting OpenSSH DefaultShell to Git Bash..." -ForegroundColor Cyan
New-Item -Path "HKLM:\SOFTWARE\OpenSSH" -Force | Out-Null
New-ItemProperty -Path "HKLM:\SOFTWARE\OpenSSH" -Name DefaultShell `
    -Value $gitBash -PropertyType String -Force | Out-Null

Write-Host "==> [4/4] Enabling ~/.ssh/authorized_keys for Administrators in sshd_config..." -ForegroundColor Cyan
$sshdConfig = "C:\ProgramData\ssh\sshd_config"
if (Test-Path $sshdConfig) {
    $content = Get-Content -Raw $sshdConfig
    $updated = $content `
        -replace '(?m)^(\s*Match Group administrators\s*)$', '# $1' `
        -replace '(?m)^(\s*AuthorizedKeysFile\s+__PROGRAMDATA__/ssh/administrators_authorized_keys\s*)$', '# $1'
    if ($updated -ne $content) {
        Set-Content -Path $sshdConfig -Value $updated -NoNewline
        Write-Host "    Commented out Match Group administrators block."
    } else {
        Write-Host "    Already configured."
    }
}
Restart-Service sshd

$ips = Get-NetIPAddress -AddressFamily IPv4 |
    Where-Object {
        $_.IPAddress -notlike "127.*" -and
        $_.IPAddress -notlike "169.254.*" -and
        $_.PrefixOrigin -ne "WellKnown"
    } |
    Select-Object -ExpandProperty IPAddress

$firstIp = ($ips | Select-Object -First 1)
if (-not $firstIp) { $firstIp = "<lan-ip>" }

Write-Host ""
Write-Host "Bootstrap complete." -ForegroundColor Green
Write-Host "  Host:     $env:COMPUTERNAME"
Write-Host "  User:     $env:USERNAME"
Write-Host "  IPv4:     $($ips -join ', ')"
Write-Host ""
Write-Host "Next, from a NixOS host run:" -ForegroundColor Yellow
Write-Host "  sudo diag-grant $env:USERNAME@$firstIp 2h"
