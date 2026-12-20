# Basic zellij integration, kept small on purpose (a better session design is to come):
# the pane title is "<project> <command>", each pane gets a random background tint, and
# ct / cc / zz apply layouts. The tab name follows the shell's project on cd (minimal
# stopgap until a plugin owns tab naming; only the focused tab is renamed).

# Project name: git repo root basename, fallback to basename of PWD
function zellij_project_name
    set -l toplevel (git rev-parse --show-toplevel 2>/dev/null)
    if test -n "$toplevel"
        basename $toplevel
    else
        basename $PWD
    end
end

# Cached project name — updated only on PWD change, not on every command
set -g __zellij_cached_project ''

# Palette of subtle Tokyo Night-adjacent background tints (base: #1a1b26)
set -g ZELLIJ_PANE_COLORS \
    '#261a1e' \
    '#1a2620' \
    '#1a1e2e' \
    '#26241a' \
    '#241a26' \
    '#1a2426' \
    '#26201a' \
    '#1a2624'

# One random tint per shell, picked once, so a `cd` never re-rolls it. Exported as CC_PANE_TINT
# for tools that recolour a pane and want to restore its own tint afterwards.
set -g __zellij_pane_color ''

function zellij_update_pane_color
    if set -q ZELLIJ
        if test -z "$__zellij_pane_color"
            set -g __zellij_pane_color $ZELLIJ_PANE_COLORS[(random 1 (count $ZELLIJ_PANE_COLORS))]
        end
        set -gx CC_PANE_TINT $__zellij_pane_color
        nohup zellij action set-pane-color --bg "$__zellij_pane_color" >/dev/null 2>&1 &
    end
end

# Pane title: "<project>" or "<project> <command>"
function zellij_update_panename
    if set -q ZELLIJ
        if test -n "$argv"
            nohup zellij action rename-pane "<$__zellij_cached_project> $argv" >/dev/null 2>&1 &
        else
            nohup zellij action rename-pane "<$__zellij_cached_project>" >/dev/null 2>&1 &
        end
    end
end

# Tab name: follow the shell's project on cd (minimal stopgap; renames the focused tab).
function zellij_update_tabname
    if set -q ZELLIJ
        set -l name $__zellij_cached_project
        if test "$PWD" = "$HOME"
            set name "~"
        end
        zellij action rename-tab "$name" >/dev/null 2>&1
    end
end

# Resolve layout file for the current project root.
# Priority: .zellij-layout.kdl in project root > ZELLIJ_LAYOUT_{USER} > ZELLIJ_LAYOUT
function zellij_resolve_layout
    set -l project_root "$argv[1]"

    # 1. Inline layout in project root
    if test -f "$project_root/.zellij-layout.kdl"
        echo "$project_root/.zellij-layout.kdl"
        return 0
    end

    # 2. User-specific preset (e.g., ZELLIJ_LAYOUT_yj)
    set -l user_var "ZELLIJ_LAYOUT_$USER"
    if set -q $user_var
        set -l preset_name $$user_var
        set -l preset_file "$HOME/.config/zellij/layouts/$preset_name.kdl"
        if test -f "$preset_file"
            echo "$preset_file"
            return 0
        end
    end

    # 3. Generic preset
    if set -q ZELLIJ_LAYOUT
        set -l preset_file "$HOME/.config/zellij/layouts/$ZELLIJ_LAYOUT.kdl"
        if test -f "$preset_file"
            echo "$preset_file"
            return 0
        end
    end

    return 1
end

# Apply project layout to the current Zellij tab.
function zellij_apply_layout
    set -l project_root (git rev-parse --show-toplevel 2>/dev/null)
    if test -z "$project_root"
        set project_root $PWD
    end

    set -l layout_file (zellij_resolve_layout "$project_root")
    if test -z "$layout_file"
        echo "No layout found for $project_root"
        return 1
    end

    zellij action override-layout "$layout_file" --apply-only-to-active-tab
    zellij action clear
end

# ct: switch to claude_terminal layout
function ct
    set -gx ZELLIJ_LAYOUT_$USER claude_terminal
    zellij_apply_layout
end

# cc: switch to claude_claude layout
function cc
    set -gx ZELLIJ_LAYOUT_$USER claude_claude
    zellij_apply_layout
end

# zz: inside Zellij → apply project layout; outside → attach/create a session named
# "<host>-<project>" (zellij forbids '/' in session names)
function zz
    if set -q ZELLIJ
        zellij_apply_layout
    else
        zellij attach --create (hostname)-(zellij_project_name)
    end
end

# On directory change: refresh the cached project, retitle the pane
function zellij_update_on_pwd --on-variable PWD
    if set -q ZELLIJ
        set -g __zellij_cached_project (zellij_project_name)
        zellij_update_panename
        zellij_update_tabname
    end
end

# On command execution: show the command in the pane title
function zellij_update_on_preexec --on-event fish_preexec
    if set -q ZELLIJ
        zellij_update_panename $argv
    end
end

# Back at the prompt: drop the command from the title
function zellij_update_on_postexec --on-event fish_postexec
    if set -q ZELLIJ
        zellij_update_panename
    end
end

# --- Initialization ---
if set -q ZELLIJ
    set -g __zellij_cached_project (zellij_project_name)
    zellij_update_panename
    zellij_update_tabname
    zellij_update_pane_color
end
