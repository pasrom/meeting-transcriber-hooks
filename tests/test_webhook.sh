# shellcheck shell=sh
# shellcheck disable=SC2154,SC2034,SC2016 # set by run.sh and lib.sh, or read there; no $ in quotes is meant to expand

webhook=$repo/webhook/webhook.sh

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

# serve_proxy ANSWER: a second server, in $proxy, for what goes to a proxy.
serve_proxy() {
    mkdir "$box/proxy"
    /usr/bin/python3 -I "$tests/server.py" "$box/proxy" "$1" &
    trap 'kill "$server" "$!"' EXIT
    tries=0
    until [ -s "$box/proxy/port" ]; do
        tries=$((tries + 1))
        [ "$tries" -le 300 ] || die "the proxy did not start"
        sleep 0.1
    done
    proxy=http://127.0.0.1:$(cat "$box/proxy/port")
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

# hurried: the hook with its waits cut to nothing, in $program.
hurried() {
    program=$box/hurried.sh
    sed "s/^waits='.*'\$/waits='0 0 0'/" "$webhook" >"$program"
    chmod 700 "$program"
    grep -qx "waits='0 0 0'" "$program" || die "the waits were not replaced"
}

test_webhook_sends_what_the_readme_lists_and_nothing_else() {
    serve 200
    config webhook "url = $address/hook?a=1&b=2"
    works "$webhook"
    requests 1
    [ "$(sed -n 1p "$web/1.head")" = 'POST /hook?a=1&b=2 HTTP/1.1' ] || die "request line"
    header 'Content-Type: application/json'
    header 'Idempotency-Key: 6F9619FF-8B86-4D01-B42D-00CF4FC964FF:notes.finished'
    if grep -qi '^authorization' "$web/1.head"; then die "a secret nobody set"; fi
    body 'b == {
        "payload_version": "1",
        "hook_api_version": "0.1.0",
        "event": "notes.finished",
        "event_id": "6F9619FF-8B86-4D01-B42D-00CF4FC964FF:notes.finished",
        "occurred_at": "2026-01-15T10:52:40.501Z",
        "job_id": "6F9619FF-8B86-4D01-B42D-00CF4FC964FF",
        "meeting": {"title": "Weekly planning"},
        "capture": {"started_at": "2026-01-15T10:00:03.112Z", "ended_at": "2026-01-15T10:46:02.871Z"},
        "recording": None, "notes": None, "transcript": None}'
    # The example in the README is this body.
    sed -n '/^```json/,/^```/p' "$repo/webhook/README.md" | sed '1d;$d' >"$box/example"
    /usr/bin/python3 -I - "$box/example" "$web/1.body" <<'EOF'
import json, sys
example, sent = (json.load(open(p, encoding="utf-8")) for p in sys.argv[1:])
sys.exit(None if example == sent else "the README shows another body")
EOF
}

test_webhook_sends_the_texts_that_are_switched_on() {
    serve 200
    config webhook "url = $address" 'notes = yes' 'transcript = yes'
    works "$webhook"
    body 'b["notes"] == {"text": "# Notes\n\nCANARY-NOTES \"quoted\" \\ back\ttab\nlast line"}'
    body 'b["transcript"] == {"text": "[00:00] Speaker A: CANARY-TRANSCRIPT"}'
}

test_webhook_sends_only_the_text_that_is_switched_on() {
    serve 200
    config webhook "url = $address" 'notes = no' 'transcript = yes'
    works "$webhook"
    body 'b["notes"] is None and b["transcript"]["text"]'
}

test_webhook_says_null_for_a_text_without_a_copy() {
    serve 200
    use notes.finished-import
    swap '"input_path":"input/notes.md"' '"input_path":null'
    config webhook "url = $address" 'notes = yes' 'transcript = yes'
    works "$webhook"
    body 'b["notes"] == b["transcript"] == {"text": None}'
    body 'b["capture"] is None and b["meeting"] == {"title": None}'
}

test_webhook_fails_when_a_named_copy_is_not_there() {
    serve 200
    mv "$box/run/input/notes.md" "$box/notes.md"
    config webhook "url = $address" 'notes = yes'
    fails "$webhook" 'the copy of the notes is not there'
    requests 0
}

# The iconv of macOS fails for a valid text when a character lies across byte 1024 and
# the output is /dev/null.
test_webhook_sends_a_german_text() {
    serve 200
    notes "$(printf '%01023dÜbung für Größe und Maß, schöne Grüße' 0)"
    config webhook "url = $address" 'notes = yes'
    works "$webhook"
    body 'b["notes"]["text"] == "0" * 1023 + "Übung für Größe und Maß, schöne Grüße"'
}

test_webhook_refuses_a_text_that_is_not_utf_8() {
    serve 200
    notes "$(printf 'CANARY \377\376')"
    config webhook "url = $address" 'notes = yes'
    fails "$webhook" 'not UTF-8'
    requests 0
}

test_webhook_sends_recordings() {
    serve 200
    config webhook "url = $address" 'notes = yes'
    use recording.finished-record-only
    works "$webhook"
    body 'b["event"] == "recording.finished" and b["job_id"] is None and b["notes"] is None'
    body 'b["recording"] == {"app_name": "Microsoft Teams", "mode": "record_only"}'
    body '"/Users/" not in text and "input" not in text'
}

test_webhook_sends_a_hostile_title_unchanged() {
    serve 200
    title '"a \"b\" \\ \\n c\nd\te\u0085\u2028\u202e/é 👩‍💻 $(id) `id` %s"'
    config webhook "url = $address"
    works "$webhook"
    body 'b["meeting"]["title"] == "a \"b\" \\ \\n c\nd\te\u0085\u2028\u202e/é 👩\u200d💻 $(id) `id` %s"'
}

test_webhook_sends_a_long_text_whole() {
    serve 200
    chmod 600 "$box/run/input/notes.md"
    /usr/bin/python3 -I -c 'print("é\"\\ line\n" * 300000, end="")' >"$box/run/input/notes.md"
    config webhook "url = $address" 'notes = yes'
    works "$webhook"
    body 'b["notes"]["text"] == ("é\"\\ line\n" * 300000)[:-1]'
}

test_webhook_does_not_send_an_event_twice() {
    serve 200
    config webhook "url = $address"
    works "$webhook"
    works "$webhook"
    requests 1
    use recording.finished
    works "$webhook"
    requests 2
}

test_webhook_tries_again_with_the_same_key() {
    serve 503 drop 429 200
    config webhook "url = $address"
    hurried
    works "$program"
    requests 4
    for number in 2 3 4; do
        same "$web/1.body" "$web/$number.body"
        same "$web/1.head" "$web/$number.head"
    done
}

test_webhook_gives_up_and_can_be_run_again() {
    serve 503 503 503 503 200
    config webhook "url = $address/CANARY-ADDRESS"
    hurried
    fails "$program" 'HTTP 503'
    requests 4
    works "$program"
    requests 5
}

test_webhook_does_not_repeat_a_refusal() {
    serve 401
    config webhook "url = $address/CANARY-ADDRESS"
    hurried
    fails "$program" 'HTTP 401'
    requests 1
}

test_webhook_does_not_follow_a_redirect() {
    serve 307
    printf 'the-secret\n' >"$box/secret"
    config webhook "url = $address" "secret_file = $box/secret"
    hurried
    fails "$program" 'HTTP 307'
    requests 1
}

test_webhook_fails_when_nobody_listens() {
    serve 200
    kill "$server"
    wait "$server" || true
    trap - EXIT
    config webhook "url = $address/CANARY-ADDRESS"
    hurried
    fails "$program" 'curl error 7'
}

# limits CONNECT STALL TIME: changes the limits of the copy in $program, in seconds.
limits() {
    sed -e "s/^connect_limit=.*/connect_limit=$1/" -e "s/^stall_limit=.*/stall_limit=$2/" \
        -e "s/^time_limit=.*/time_limit=$3/" "$program" >"$box/limits.sh"
    [ "$(grep -cxE "(connect_limit=$1|stall_limit=$2|time_limit=$3)" "$box/limits.sh")" -eq 3 ] ||
        die "the limits were not replaced"
    program=$box/limits.sh
    chmod 700 "$program"
}

# took_at_most SECONDS: since $began.
took_at_most() {
    took=$(($(date +%s) - began))
    printf 'took %s seconds\n' "$took"
    [ "$took" -le "$1" ] || die "expected at most $1 seconds"
}

test_webhook_tries_again_when_nothing_moves() {
    serve hang 200
    config webhook "url = $address"
    hurried
    limits 10 2 60
    began=$(date +%s)
    works "$program"
    requests 2
    took_at_most 30
}

# A long transcript on a slow line: it takes longer than the limit for a standstill.
test_webhook_lets_a_slow_transfer_finish() {
    serve slow
    chmod 600 "$box/run/input/notes.md"
    /usr/bin/python3 -I -c 'print("line of notes\n" * 600000, end="")' >"$box/run/input/notes.md"
    config webhook "url = $address" 'notes = yes'
    hurried
    limits 10 3 60
    began=$(date +%s)
    works "$program"
    requests 1
    [ "$(($(date +%s) - began))" -ge 4 ] || die "the server was not slow"
}

# All tries together have to end before the app ends the hook.
test_webhook_stays_within_its_time() {
    [ "$(sed -n 's/^time_limit=\([0-9]*\)$/\1/p' "$webhook")" -le 570 ] || die "too close to ten minutes"
    serve hang
    config webhook "url = $address"
    hurried
    limits 5 60 8
    began=$(date +%s)
    fails "$program" 'curl error 28'
    requests 1
    took_at_most 16
}

test_webhook_does_not_wait_past_its_time() {
    serve 503
    config webhook "url = $address"
    program=$webhook
    limits 5 60 20
    began=$(date +%s)
    fails "$program" 'HTTP 503'
    requests 3
    took_at_most 18
}

# Waiting for another run counts too: the app counts from the start.
test_webhook_counts_the_time_it_waits_for_another_run() {
    serve 200
    config webhook "url = $address"
    hurried
    limits 5 60 2
    state=$user/.local/state/meeting-transcriber-hooks/webhook
    mkdir -p "$state"
    /usr/bin/perl -e 'open(L, ">", $ARGV[0]); flock(L, 2); open(R, ">", $ARGV[1]); sleep 4' \
        "$state/lock" "$box/locked" &
    holder=$!
    until [ -e "$box/locked" ]; do sleep 0.1; done
    fails "$program" 'no time was left'
    wait "$holder"
    requests 0
}

# killed_next_run_goes_on FILE: once FILE is there, kills a run that waits in curl, security or sleep, which then goes
# on by itself, and expects the next run not to wait for it.
killed_next_run_goes_on() {
    (
        side=-second
        start "$program"
    ) &
    other=$!
    tries=0
    until [ -s "$1" ]; do
        tries=$((tries + 1))
        [ "$tries" -le 300 ] || die "the first run did not come that far"
        sleep 0.1
    done
    sleep 1
    kill -KILL "$other"
    wait "$other" || true
    began=$(date +%s)
    works "$program"
    took_at_most 12
}

test_webhook_killed_in_a_request_leaves_no_lock() {
    serve hang 200
    config webhook "url = $address"
    program=$webhook
    killed_next_run_goes_on "$web/1.head"
    requests 2
}

test_webhook_killed_between_two_tries_leaves_no_lock() {
    serve 503 200
    config webhook "url = $address"
    program=$box/waiting.sh
    sed "s/^waits='.*'\$/waits='25'/" "$webhook" >"$program"
    chmod 700 "$program"
    killed_next_run_goes_on "$web/1.head"
    requests 2
}

test_webhook_killed_while_the_keychain_asks_leaves_no_lock() {
    serve 200
    printf '#!/bin/sh\n[ -e "%s" ] || { echo x >"%s"; sleep 25; }\necho secret\n' \
        "$box/asked" "$box/asked" >"$box/security"
    chmod 700 "$box/security"
    program=$box/keychain.sh
    sed "s|/usr/bin/security|$box/security|" "$webhook" >"$program"
    chmod 700 "$program"
    config webhook "url = $address" 'secret_keychain = x'
    killed_next_run_goes_on "$box/asked"
    requests 1
}

test_webhook_sends_the_same_event_once_when_started_twice() {
    serve late
    config webhook "url = $address"
    (
        side=-second
        start "$webhook"
    ) &
    other=$!
    sleep 1
    works "$webhook"
    wait "$other" || die "the first run failed"
    requests 1
}

test_webhook_refuses_an_event_id_that_adds_a_header() {
    serve 200
    config webhook "url = $address"
    for id in 'a\r\nX-Inj: 1' 'a\nb' 'a\u007f' 'é'; do
        use notes.finished
        swap '"event_id":"6F9619FF-8B86-4D01-B42D-00CF4FC964FF:notes.finished"' "\"event_id\":\"$id\""
        fails "$webhook" 'event_id cannot be sent'
    done
    requests 0
}

test_webhook_takes_brackets_in_the_address_as_they_are() {
    serve 200
    config webhook "url = $address/{a,b}/[1-3]"
    works "$webhook"
    requests 1
    [ "$(sed -n 1p "$web/1.head")" = 'POST /{a,b}/[1-3] HTTP/1.1' ] || die "another address"
}

test_webhook_leaves_out_control_characters() {
    serve 200
    title '"a\u0001b\u001f\u000bc"'
    config webhook "url = $address"
    works "$webhook"
    body 'b["meeting"]["title"] == "abc"'
}

test_webhook_needs_a_whole_path_to_the_secret() {
    printf 'secret\n' >"$box/run/secret"
    for path in secret ./secret '~other/secret'; do
        config webhook 'url = http://127.0.0.1:9/' "secret_file = $path"
        fails "$webhook" 'secret_file in the settings has to start with / or ~/'
    done
}

test_webhook_sends_the_secret_from_a_file() {
    serve 200
    printf 'a "quoted" \\ secret\n' >"$box/secret"
    config webhook "url = $address" "secret_file = $box/secret"
    works "$webhook"
    header 'Authorization: Bearer a "quoted" \ secret'
}

test_webhook_refuses_an_unsafe_secret_file() {
    serve 200
    config webhook "url = $address" "secret_file = $box/secret"
    fails "$webhook" 'the file secret_file names'
    printf 'CANARY-SECRET\n' >"$box/secret"
    for mode in 640 604 644; do
        chmod "$mode" "$box/secret"
        fails "$webhook" 'chmod 600'
    done
    chmod 600 "$box/secret"
    printf 'CANARY-SECRET\nX-Other: 1\n' >"$box/secret"
    fails "$webhook" 'one line'
    printf 'CANARY\rX: 1\n' >"$box/secret"
    fails "$webhook" 'one line'
    printf '\n' >"$box/secret"
    fails "$webhook" 'empty'
    requests 0
}

# No real Keychain here: a stand-in takes the place of the system's program.
test_webhook_sends_the_secret_from_the_keychain() {
    serve 200
    cat >"$box/security" <<'EOF'
#!/bin/sh
[ "$*" = 'find-generic-password -s my hook -w' ] && echo from-the-keychain
EOF
    chmod 700 "$box/security"
    sed "s|/usr/bin/security|$box/security|" "$webhook" >"$box/keychain.sh"
    chmod 700 "$box/keychain.sh"
    if cmp -s "$webhook" "$box/keychain.sh"; then die "nothing was replaced"; fi
    config webhook "url = $address" 'secret_keychain = another'
    fails "$box/keychain.sh" 'has no entry of the name in secret_keychain, or access to it was denied'
    requests 0
    config webhook "url = $address" 'secret_keychain = my hook'
    works "$box/keychain.sh"
    header 'Authorization: Bearer from-the-keychain'
}

test_webhook_refuses_two_secrets() {
    printf 'secret\n' >"$box/secret"
    config webhook 'url = http://127.0.0.1:9/' "secret_file = $box/secret" 'secret_keychain = x'
    fails "$webhook" 'not both'
}

test_webhook_refuses_an_address_that_is_not_safe() {
    printf '%s\n' '' 'example.com/x' 'http://example.com/' 'http://localhost.example.com/' \
        'http://localhost:80@example.com/' 'http://127.0.0.1@example.com/' 'http://127.0.0.10/' \
        'http://localhost:80:80/' 'http://localhost\@example.com/' 'ftp://localhost/' 'file:///etc/hosts' \
        'https://user:word@example.com/' 'https://' 'https:///x' 'https://example.com/a b' \
        'https://example.com/"x' >"$box/addresses"
    hurried
    while IFS= read -r bad; do
        config webhook "url = $bad"
        printf 'address %s\n' "$bad"
        fails "$program" 'url'
        # Refused before curl was asked.
        if grep -q 'curl' "$box/err"; then die "the address was used"; fi
    done <"$box/addresses"
}

# Nothing leaves the Mac here: curl is told to talk to the server of the tests.
test_webhook_uses_tls_for_https() {
    serve 200
    config webhook "url = https://127.0.0.1:${address##*:}/"
    hurried
    fails "$program" 'curl error'
    requests 0
}

test_webhook_sends_to_this_mac_without_a_proxy() {
    serve 200
    serve_proxy 200
    config webhook "url = $address"
    works "$webhook"
    requests 1
    [ -z "$(find "$box/proxy" -name '*.head')" ] || die "the proxy got the request"
}

test_webhook_uses_a_proxy_for_https() {
    serve 200
    serve_proxy 403
    config webhook "url = https://127.0.0.1:${address##*:}/"
    hurried
    fails "$program" 'curl error'
    [ -n "$(find "$box/proxy" -name '*.head')" ] || die "the proxy was not asked"
}

# Copied as it is, the sample is refused before anything is looked up or sent.
test_webhook_refuses_the_sample_settings() {
    sed -n "/<<'EOF'\$/,/^EOF/p" "$repo/webhook/README.md" | sed '1d;$d' >"$configs/webhook.conf"
    grep -qx 'url = REPLACE-ME' "$configs/webhook.conf" || die "the sample has another address"
    if grep -q '^secret' "$configs/webhook.conf"; then die "the sample sends a secret"; fi
    fails "$webhook" 'url in the settings has to start with https://'
}

# The steps of the main README, done twice with this hook. Both tries have to arrive,
# without a word about removing what the hook remembers of real meetings.
test_webhook_can_be_tried_again_as_the_readme_says() {
    serve 200
    config webhook "url = $address"
    mkdir "$user/MeetingHooks"
    install -m 755 "$webhook" "$user/MeetingHooks/"
    sed -n '/^sample=/,/^```/p' "$repo/README.md" | sed -e '$d' -e 's/copy-notes\.sh/webhook.sh/' >"$box/try.sh"
    grep -q 'MeetingHooks/webhook\.sh' "$box/try.sh" || die "no steps in the README"
    for try in 1 2; do
        (cd "$repo" && env -i HOME="$user" TMPDIR="$box/tmp" PATH="$PATH" /bin/sh "$box/try.sh") >"$box/said"
        grep -qx worked "$box/said" || die "try $try did not work"
        requests "$try"
    done
    if cmp -s "$web/1.head" "$web/2.head"; then die "the same event_id twice"; fi
}

test_webhook_ignores_a_curlrc() {
    serve 200
    printf 'header = "X-From-Curlrc: 1"\n' >"$user/.curlrc"
    config webhook "url = $address"
    works "$webhook"
    if grep -qi curlrc "$web/1.head"; then die "the curlrc was read"; fi
}

# While a request is under way, other programs can read the arguments of curl. And
# when the app ends the hook, nothing stays behind and nothing counts as sent.
test_webhook_keeps_secrets_out_of_arguments_and_cleans_up_when_ended() {
    serve hang
    printf 'word-that-is-secret\n' >"$box/secret"
    config webhook "url = $address/path-that-is-secret" "secret_file = $box/secret"
    set -m # a process group of its own, as the app gives it
    (start "$webhook") &
    hook=$!
    set +m
    tries=0
    until [ -s "$web/1.head" ]; do
        tries=$((tries + 1))
        [ "$tries" -le 300 ] || die "no request"
        sleep 0.1
    done
    ps -axww -o command >"$box/processes"
    kill -TERM -- "-$hook"
    ended=0
    wait "$hook" || ended=$?
    grep -q '[c]url' "$box/processes" || die "curl was not running"
    if grep 'that-is-secret' "$box/processes"; then die "a secret is in the arguments"; fi
    [ "$ended" -ne 0 ] || die "ended, and reported success"
    [ -z "$(ls -A "$box/tmp")" ] || die "a temporary file was left behind"
    [ -z "$(find "$user/.local" -type f ! -name lock)" ] || die "counted as sent"
}
