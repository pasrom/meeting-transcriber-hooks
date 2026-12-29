# shellcheck shell=sh
# shellcheck disable=SC2154 # box and tests are set by run.sh, zone, side and proxy by a test
# Helpers of the tests. $box is the folder of the running test.

die() {
    printf '%s\n' "$1"
    exit 1
}

# A stand-in for the user's folder, a temporary folder, and a working folder as the
# app makes one. The words starting with CANARY must never show up in what a hook
# writes to standard error.
new_box() {
    user=$box/user
    dest=$user/dest
    configs=$user/.config/meeting-transcriber-hooks
    mkdir -p "$dest" "$configs" "$box/tmp" "$box/tmp-second" "$box/run/input"
    printf '# Notes\n\nCANARY-NOTES "quoted" \\ back\ttab\nlast line\n' >"$box/run/input/notes.md"
    printf '[00:00] Speaker A: CANARY-TRANSCRIPT\n' >"$box/run/input/transcript.txt"
    chmod 400 "$box/run/input/"*
    event=$box/event.json
    zone=
    side=
    proxy=
    use notes.finished
}

# use SAMPLE: the event is this sample of the app.
use() { cat "$tests/samples/$1.json" >"$event"; }

# swap OLD NEW: replaces text in the event, and fails when there is none.
swap() {
    swap_text=$(cat "$event")
    swap_before=${swap_text%%"$1"*}
    [ "$swap_before" != "$swap_text" ] || die "the event has no $1"
    printf '%s%s%s\n' "$swap_before" "$2" "${swap_text#*"$1"}" >"$event"
}

# title JSON: the title of the meeting, as a JSON value.
title() { swap '"title":"Weekly planning"' "\"title\":$1"; }

# notes TEXT: other notes.
notes() {
    chmod 600 "$box/run/input/notes.md"
    printf '%s\n' "$1" >"$box/run/input/notes.md"
    chmod 400 "$box/run/input/notes.md"
}

# in_create PROGRAM LINE: a copy of a hook in $program that runs LINE at the start of
# create(), which is between the look at the destination and the write.
in_create() {
    program=$box/changed.sh
    line=$2 awk '{ print } $0 == "create() (" { print ENVIRON["line"] }' "$1" >"$program"
    chmod 700 "$program"
    if cmp -s "$1" "$program"; then die "nothing was added"; fi
}

# without_perl PROGRAM: a copy of a hook in $program that finds every tool but perl.
without_perl() {
    program=$box/changed.sh
    mkdir "$box/bin"
    ln -s /usr/bin/* /bin/* /usr/sbin/* /sbin/* "$box/bin/" 2>/dev/null || true
    mv "$box/bin/perl" "$box/"
    sed "s|^PATH=.*|PATH=$box/bin|" "$1" >"$program"
    chmod 700 "$program"
    if cmp -s "$1" "$program"; then die "nothing was replaced"; fi
}

# config HOOK LINE...: writes the settings of a hook.
config() {
    config_hook=$1
    shift
    printf '%s\n' "$@" >"$configs/$config_hook.conf"
}

# start PROGRAM: becomes the hook, started as the app does it. A test can set $zone, a
# time zone, which the app leaves to the settings of the Mac, and $side, to keep a second
# run at the same time apart. $proxy sets a proxy, which the app does not.
start() {
    cd "$box/run" || exit 1
    exec env -i HOME="$user" USER=me LOGNAME=me SHELL=/bin/zsh TMPDIR="$box/tmp$side" \
        LANG=en_US.UTF-8 ${zone:+TZ="$zone"} ${proxy:+http_proxy="$proxy"} ${proxy:+https_proxy="$proxy"} \
        PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin \
        "$1" <"$event" >"$box/out$side" 2>"$box/err$side"
}

# run PROGRAM: starts a hook and leaves its exit code in $code.
run() {
    code=0
    (start "$1") || code=$?
    printf 'exit code %s\n' "$code"
    cat "$box/err"
    if grep -q CANARY "$box/err"; then die "an error message holds text of the meeting"; fi
    [ ! -s "$box/out" ] || die "standard output is reserved"
    [ -z "$(ls -A "$box/tmp")" ] || die "a temporary file was left behind"
}

works() {
    run "$1"
    [ "$code" -eq 0 ] || die "the hook failed"
}

# fails PROGRAM TEXT: the hook fails and says why.
fails() {
    run "$1"
    [ "$code" -ne 0 ] || die "the hook reported success"
    grep -qF -- "$2" "$box/err" || die "the message does not say: $2"
}

# holds N: so many entries are in the destination.
holds() {
    ls -lA "$dest"
    [ "$(find "$dest" -mindepth 1 -maxdepth 1 -print0 | tr -dc '\000' | wc -c)" -eq "$1" ] ||
        die "expected $1 entries"
}

same() { cmp "$1" "$2" || die "not the same content"; }
