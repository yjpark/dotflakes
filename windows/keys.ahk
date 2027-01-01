#Requires AutoHotkey v2.0
#SingleInstance Force

; ============================================================================
; keys.ahk — minimal global shortcuts for Windows (AutoHotkey v2)
;
; Scope:
;   * Ctrl+Tab        -> Win+Tab (Task View)
;   * Ctrl+Alt+<key>  -> Focus running app, or launch it if not running
;                        (aligned with logical keys in darwin/kanata/kanata.kbd)
;   * Shift+Ctrl+Alt+r -> Reload this script
;
; Autostart: place a shortcut to this file in shell:startup.
; ============================================================================

; Keep hidden background/tray helper windows out of WinExist/WinActivate
; (important for Electron apps like Chrome, Obsidian, Bitwarden, Antigravity).
DetectHiddenWindows(false)

FocusOrLaunch(winTitle, launchCmd := "") {
    if hwnd := WinExist(winTitle) {
        if WinGetMinMax(hwnd) == -1
            WinRestore(hwnd)
        WinActivate(hwnd)
        return
    }
    if launchCmd != "" {
        try Run(launchCmd)
        catch as err {
            ToolTip("Failed to launch: " launchCmd "`n" err.Message)
            SetTimer(() => ToolTip(), -2500)
        }
    }
}

; Task View (matches macOS Ctrl+Tab -> Mission Control)
^Tab::Send("#{Tab}")

; Live reload (matches macOS Shift+Ctrl+Alt+r)
+^!r::Reload()

; ----------------------------------------------------------------------------
; Global quick switcher (Ctrl+Alt+<key>)
; ----------------------------------------------------------------------------
^!`::FocusOrLaunch("ahk_exe wezterm-gui.exe", "wezterm-gui.exe")
^!a::FocusOrLaunch("ahk_exe Antigravity.exe", EnvGet("LOCALAPPDATA") "\Programs\Antigravity\Antigravity.exe")
^!o::FocusOrLaunch("ahk_exe Obsidian.exe", EnvGet("LOCALAPPDATA") "\Programs\Obsidian\Obsidian.exe")
^!e::FocusOrLaunch("ahk_exe zed.exe", EnvGet("LOCALAPPDATA") "\Programs\Zed\Zed.exe")
^!f::FocusOrLaunch("ahk_class CabinetWClass", "explorer.exe")
^!t::FocusOrLaunch("ahk_exe WindowsTerminal.exe", "wt.exe")
^!n::FocusOrLaunch("ahk_exe Gemini.exe", EnvGet("LOCALAPPDATA") "\Programs\Gemini\Gemini.exe")
^!m::FocusOrLaunch("ahk_exe chrome.exe", "chrome.exe")
^!b::FocusOrLaunch("ahk_exe Bitwarden.exe", EnvGet("LOCALAPPDATA") "\Programs\Bitwarden\Bitwarden.exe")
