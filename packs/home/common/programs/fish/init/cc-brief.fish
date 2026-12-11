# After a `claude…` command returns (c, ck, ce, claude-api, plain claude), print the
# brief its SessionEnd hook left for this terminal (session-touched.py, in the claude
# pack's scripts, installed to ~/.claude/scripts): a model-written summary of the session,
# its commits, the cases it touched (where beans are used) and the resume id. The hook has
# no terminal of its own, so it keys the file by the TUI's pts.
# While `<pts>.pending` exists the summary is still being written: wait up to 90 s for it
# (Ctrl-C prints the plain brief at once). A brief older than two minutes belongs to some
# other exit and is dropped unprinted. CC_BRIEF_MODEL=off skips the model summary.
function __cc_brief --on-event fish_postexec
    string match -qr '^\s*(command\s+)?claude' -- $argv[1]; or return
    set -l dir /tmp/cc-brief
    set -q XDG_RUNTIME_DIR; and set dir $XDG_RUNTIME_DIR/cc-brief
    set -l f $dir/(tty | string replace -r '^/dev/' '' | string replace -a / -)
    test -f $f; or return
    if test (math (date +%s) - (path mtime $f)) -ge 120
        rm -f $f $f.pending
        return
    end
    if test -f $f.pending
        set_color normal
        printf 'summarizing the session… (Ctrl-C to skip)'
        set -l waited 0
        while test -f $f.pending; and test $waited -lt 180
            sleep 0.5; or break
            set waited (math $waited + 1)
        end
        printf '\r\033[K'
    end
    set_color normal
    cat $f
    set_color normal
    rm -f $f $f.pending
end
