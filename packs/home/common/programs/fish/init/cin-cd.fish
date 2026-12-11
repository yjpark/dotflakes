# `cin <container>` can pass the directory to start in as CIN_CD (an abbr per
# container sets it). login(1) always chdirs to $HOME before it starts
# the shell, so the cd has to happen here instead. Unset after use, or every
# nested fish would jump back to that directory.
if set -q CIN_CD
    set -l cin_dir (string replace -r '^~' $HOME -- $CIN_CD)
    test -d "$cin_dir"; and cd "$cin_dir"
    set -e CIN_CD
end
