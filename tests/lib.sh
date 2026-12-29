# shellcheck shell=sh
# shellcheck disable=SC2154,SC2034 # box and tests are set by run.sh, zone, side, proxy and settings_fd by a test, or used there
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
    settings_fd=3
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

# hand_over LINE...: from now on the hook gets these settings as the app gives them to a
# hook that comes with it, on descriptor 3 and with a variable that says so ($settings_fd).
hand_over() { printf '%s\n' "$@" >"$box/handed"; }

# setup HOOK: the least settings a hook works with, and $program.
setup() {
    program=$repo/$1/$1.sh
    case $1 in
    webhook) config webhook 'url = http://127.0.0.1:9/' ;;
    *) config "$1" "folder = $dest" ;;
    esac
}

# Nothing was written, sent or remembered.
did_nothing() {
    holds 0
    [ ! -e "$user/.local" ] || die "the event was remembered"
}

# start PROGRAM: becomes the hook, started as the app does it. A test can set $zone, a
# time zone, which the app leaves to the settings of the Mac, and $side, to keep a second
# run at the same time apart. $proxy sets a proxy, which the app does not.
start() {
    cd "$box/run" || exit 1
    if [ -e "$box/handed" ]; then
        cp "$box/handed" "$box/handed$side.now"
        exec 3<"$box/handed$side.now"
        rm "$box/handed$side.now"
        handed_as=MEETING_TRANSCRIBER_HOOK_SETTINGS_FD=$settings_fd
    else
        handed_as=
    fi
    exec env -i ${handed_as:+"$handed_as"} HOME="$user" USER=me LOGNAME=me SHELL=/bin/zsh TMPDIR="$box/tmp$side" \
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

# serve ANSWER...: starts the server of the tests and leaves its address in $address.
serve() {
    web=$box/web
    mkdir "$web"
    /usr/bin/python3 -I "$tests/server.py" "$web" "$@" &
    server=$!
    trap 'kill "$server"' EXIT
    tries=0
    until [ -s "$web/port" ]; do
        tries=$((tries + 1))
        [ "$tries" -le 300 ] || die "the server did not start"
        sleep 0.1
    done
    address=http://127.0.0.1:$(cat "$web/port")
}

# requests N: so many requests arrived.
requests() {
    [ "$(find "$web" -name '*.head' | wc -l)" -eq "$1" ] || die "expected $1 requests"
}

# header LINE: the first request has this header.
header() {
    tr -d '\r' <"$web/1.head" | grep -qixF -- "$1" || {
        cat "$web/1.head"
        die "no header $1"
    }
}

# body FIRST PYTHON: a condition on the body of the first request, as b.
body() {
    /usr/bin/python3 -I - "$web/1.body" "$1" <<'EOF'
import json, sys
text = open(sys.argv[1], encoding="utf-8").read()
b = json.loads(text)
if not eval(sys.argv[2]):
    sys.exit(f"not so: {sys.argv[2]}\n{text}")
EOF
}

# took_at_most SECONDS: since $began.
took_at_most() {
    took=$(($(date +%s) - began))
    printf 'took %s seconds\n' "$took"
    [ "$took" -le "$1" ] || die "expected at most $1 seconds"
}
