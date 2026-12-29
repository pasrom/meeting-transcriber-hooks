# shellcheck shell=sh
# shellcheck disable=SC2154,SC2034,SC2016 # set by run.sh and lib.sh, or read there; no $ in quotes is meant to expand
# How the app starts a hook that comes with it: settings on descriptor 3.

instance=0B5E7C1A-3D7F-4E0B-9C55-7A1D2F3E4B60
webhook=$repo/webhook/webhook.sh
app_hooks='copy-notes obsidian webhook'

# built_in HOOK LINE...: hands over the usual settings of a hook, and these lines.
built_in() {
    program=$repo/$1/$1.sh
    case $1 in
    webhook) usual='url = http://127.0.0.1:9/' ;;
    *) usual="folder = $dest" ;;
    esac
    shift
    hand_over "$usual" "instance = $instance" "$@"
}

test_settings_from_the_app_are_used_and_not_the_file() {
    mkdir "$user/of-the-file"
    for hook in copy-notes obsidian; do
        config "$hook" "folder = $user/of-the-file"
        built_in "$hook"
        works "$program"
    done
    holds 2
    [ -z "$(ls -A "$user/of-the-file")" ] || die "the file was used"
}

test_an_open_descriptor_alone_means_nothing() {
    printf 'folder = /nowhere\n' >"$box/open"
    for hook in copy-notes obsidian; do
        config "$hook" "folder = $dest"
        works "$repo/$hook/$hook.sh" 3<"$box/open"
    done
    holds 2
}

# To take the file instead could send a meeting to another address.
test_settings_that_do_not_arrive_fail_without_a_look_at_the_file() {
    for hook in $app_hooks; do
        setup "$hook"
        hand_over
        : >"$box/handed"
        fails "$program" 'the app handed over no settings'
        sed 's/^set -eu$/set -eu; exec 3<\&-/' "$program" >"$box/closed.sh"
        chmod 700 "$box/closed.sh"
        built_in "$hook"
        fails "$box/closed.sh" 'the app handed over no settings'
        for settings_fd in 4 '' x; do fails "$program" 'in a way this hook does not know'; done
        settings_fd=3
        did_nothing
    done
}

test_settings_from_the_app_are_checked_like_the_file() {
    for hook in $app_hooks; do
        built_in "$hook" 'CANARY = CANARY'
        fails "$program" 'line 3 of the settings has a name this hook does not know'
        built_in "$hook" 'CANARY'
        fails "$program" 'line 3 of the settings is not like'
        did_nothing
    done
    built_in copy-notes 'transcript = CANARY'
    fails "$program" 'line 3 of the settings has to say yes or no'
    built_in copy-notes 'transcript = "yes"'
    fails "$program" 'line 3 of the settings has quotes'
    did_nothing
}

# With a second address, the secret of the first would go there.
test_a_name_that_comes_twice_from_the_app_is_refused() {
    hand_over "folder = $dest" "instance = $instance" "folder = $dest"
    fails "$repo/copy-notes/copy-notes.sh" 'line 3 of the settings has a name that was there before'
    built_in copy-notes 'transcript = no' "instance = $instance"
    fails "$program" 'line 4 of the settings has a name that was there before'
    did_nothing
}

# It becomes part of a path.
test_the_instance_has_to_be_a_uuid() {
    for hook in $app_hooks; do
        for bad in ../../x '' 0B5E7C1A "$instance/x" 0B5E7C1A-3D7F-4E0B-9C55-7A1D2F3E4B6. "$instance$instance" \
            ------------------------------------ 0B5E7C1-A3D7F-4E0B-9C55-7A1D2F3E4B60 \
            0B5E7C1A-3D7F-4E0B-9C55-7A1D2F3E4B-0; do
            built_in "$hook"
            hand_over "instance = $bad"
            fails "$program" 'line 1 of the settings has no UUID'
        done
        setup "$hook"
        case $hook in
        webhook) hand_over 'url = http://127.0.0.1:9/' ;;
        *) hand_over "folder = $dest" ;;
        esac
        fails "$program" 'the app handed over no instance'
        did_nothing
    done
}

test_the_file_cannot_hold_what_only_the_app_says() {
    for hook in $app_hooks; do
        for line in "instance = $instance" 'test = yes' 'secret = CANARY'; do
            setup "$hook"
            printf '%s\n' "$line" >>"$configs/$hook.conf"
            fails "$program" 'line 2 of the settings has a name this hook does not know'
            did_nothing
        done
    done
}

# What one has done must not count for another: it can have another folder or address.
test_every_instance_remembers_for_itself() {
    for hook in copy-notes obsidian; do
        config "$hook" "folder = $dest"
        works "$repo/$hook/$hook.sh"
        dest_before=$dest
        for id in "$instance" 1B5E7C1A-3D7F-4E0B-9C55-7A1D2F3E4B60; do
            dest=$user/$hook-$id
            mkdir "$dest"
            hand_over "folder = $dest" "instance = $id"
            works "$repo/$hook/$hook.sh"
            works "$repo/$hook/$hook.sh"
            holds 1
            [ -d "$user/.local/state/meeting-transcriber-hooks/$hook-$id" ] || die "no state of its own"
        done
        dest=$dest_before
        mv "$box/handed" "$box/handed-$hook"
    done
}

# A run of another instance that waits for its server holds nobody up.
test_every_instance_has_a_lock_of_its_own() {
    state=$user/.local/state/meeting-transcriber-hooks/copy-notes
    mkdir -p "$state"
    /usr/bin/perl -e 'open(L, ">", $ARGV[0]); flock(L, 2); open(R, ">", $ARGV[1]); sleep 5; open(R, ">", $ARGV[2])' \
        "$state/lock" "$box/locked" "$box/unlocked" &
    holder=$!
    until [ -e "$box/locked" ]; do sleep 0.1; done
    built_in copy-notes
    works "$program"
    [ ! -e "$box/unlocked" ] || die "waited for another instance"
    kill "$holder"
}

# watched PROGRAM: a copy in $program that finds, in place of some tools, ones that look
# for what they must not get.
watched() {
    program=$box/watched.sh
    mkdir "$box/bin"
    ln -s /usr/bin/* /bin/* /usr/sbin/* /sbin/* "$box/bin/" 2>/dev/null || true
    for tool in mktemp cat plutil curl shasum date; do
        real=$(PATH=/usr/bin:/bin command -v "$tool")
        rm "$box/bin/$tool"
        {
            printf '#!/bin/sh\necho %s >>"%s"\n' "$tool" "$box/started"
            printf 'if ( : <&3 ) 2>/dev/null; then echo "%s has descriptor 3" >>"%s"; fi\n' "$tool" "$box/leaks"
            printf 'if env | grep -q -e MEETING_TRANSCRIBER -e CANARY; then echo "%s has it in its environment" >>"%s"; fi\n' \
                "$tool" "$box/leaks"
            printf 'if grep -rq CANARY-SECRET "$TMPDIR"; then echo "%s finds a file with it" >>"%s"; fi\n' "$tool" "$box/leaks"
            printf 'case "$*" in *CANARY*) echo "%s has it as an argument" >>"%s" ;; esac\n' "$tool" "$box/leaks"
            printf 'exec %s "$@"\n' "$real"
        } >"$box/bin/$tool"
        chmod 700 "$box/bin/$tool"
    done
    # And names the shell got from outside: it would hand on what they hold from then on.
    outside='given line value name url folder secret secret_file secret_keychain'
    sed -e "s|^PATH=.*|PATH=$box/bin|" -e "s|^set -eu\$|&; for v in $outside; do export \"\$v=x\"; done|" \
        "$1" >"$program"
    grep -q '; do export' "$program" || die "nothing was exported"
    chmod 700 "$program"
}

test_no_other_program_gets_the_settings() {
    serve 200
    hand_over "url = $address/CANARY-ADDRESS" "instance = $instance" 'secret = CANARY-SECRET'
    watched "$repo/webhook/webhook.sh"
    works "$program"
    header 'Authorization: Bearer CANARY-SECRET'
    for tool in mktemp cat plutil curl shasum date; do
        grep -qx "$tool" "$box/started" || die "$tool was not watched"
    done
    if [ -e "$box/leaks" ]; then
        sort -u "$box/leaks"
        die "a program got something"
    fi
}

test_webhook_takes_a_secret_from_the_app_as_it_is() {
    serve 200
    # shellcheck disable=SC2016 # nothing in it is meant to expand
    hand_over "url = $address" "instance = $instance" 'secret = a "b" \ $(id) = # c'
    works "$webhook"
    # shellcheck disable=SC2016
    header 'Authorization: Bearer a "b" \ $(id) = # c'
}

test_webhook_refuses_an_unusable_secret_from_the_app() {
    serve 200
    # Without the secret it could still be accepted, from anybody.
    for empty in 'secret =' 'secret =   '; do
        hand_over "url = $address" "instance = $instance" "$empty"
        fails "$webhook" 'the secret is empty'
    done
    hand_over "url = $address" "instance = $instance" "$(printf 'secret = CANARY\033x')"
    fails "$webhook" 'without control characters'
    for other in secret_file secret_keychain; do
        hand_over "url = $address" "instance = $instance" 'secret = CANARY' "$other = CANARY"
        fails "$webhook" 'more than one secret'
    done
    requests 0
}

# A trial that finds the file of an earlier one, and writes nothing, would prove nothing.
test_a_trial_writes_a_file_of_its_own_each_time() {
    for hook in copy-notes obsidian; do
        dest=$user/dest-$hook
        mkdir "$dest"
        built_in "$hook" 'test = yes'
        works "$program"
        works "$program"
        holds 2
        for file in "$dest"/*; do
            printf '%s\n' "${file##*/}" |
                grep -Eqx 'Meeting Transcriber test \[[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}\.[0-9]{2}\.[0-9]{2}\]( 2)?\.md' ||
                die "$hook: another name"
            grep -q 'This is a test' "$file" || die "$hook: does not say what it is"
        done
        if grep -rq CANARY "$dest"; then die "$hook: a trial holds text of a meeting"; fi
        [ ! -e "$user/.local" ] || die "$hook: a trial was remembered"
        # And the event still counts as new.
        built_in "$hook" 'test = no'
        works "$program"
        holds 3
        mv "$user/.local" "$box/state-$hook"
    done
}

# Notes with the name and the text of a trial would count as copied already.
test_no_meeting_gets_the_name_of_a_trial() {
    for hook in copy-notes obsidian; do
        dest=$user/dest-$hook
        mkdir "$dest"
        built_in "$hook" 'test = yes'
        works "$program"
        file=$(ls "$dest")
        use notes.finished
        title "\"${file%.md}\""
        swap 20260115_1100_weekly_planning_6f9619ff "${file%.md}"
        notes "$(cat "$dest/$file")"
        built_in "$hook"
        works "$program"
        holds 2
        [ "$(find "$dest" -name '*test \[*' | wc -l)" -eq 1 ] || die "$hook: a meeting has the name of a trial"
        mv "$user/.local" "$box/state-$hook"
    done
}

# "It worked" would be wrong, as nothing was written or sent.
test_a_trial_with_an_event_the_hook_ignores_fails() {
    for hook in $app_hooks; do
        case $hook in
        webhook) use notes.finished && swap '"event":"notes.finished"' '"event":"transcript.finished"' ;;
        *) use recording.finished ;;
        esac
        built_in "$hook" 'test = yes'
        fails "$program" 'a test needs an event this hook is made for'
        built_in "$hook"
        works "$program"
        did_nothing
    done
}

test_a_trial_fails_where_the_hook_cannot_write() {
    for hook in copy-notes obsidian; do
        built_in "$hook" 'test = yes'
        chmod 500 "$dest"
        fails "$program" 'cannot write into the folder'
        chmod 700 "$dest"
    done
}

test_webhook_marks_a_trial_and_sends_no_text() {
    serve 200
    title '"CANARY-TITLE"'
    hand_over "url = $address" "instance = $instance" 'secret = word' 'notes = yes' 'transcript = yes' 'test = yes'
    works "$webhook"
    works "$webhook"
    requests 2
    header 'Authorization: Bearer word'
    body 'b["test"] is True and b["meeting"] == {"title": "Test from Meeting Transcriber"}'
    body 'b["notes"] is None and b["transcript"] is None and "CANARY" not in text'
    [ ! -e "$user/.local" ] || die "a trial was remembered"
    # The same event as a real one still goes out, without the mark.
    hand_over "url = $address" "instance = $instance" 'test = no'
    works "$webhook"
    requests 3
    if grep -q '"test"' "$web/3.body"; then die "a real meeting is marked as a test"; fi
    # A receiver that knows a key takes the request for one it has.
    for number in 1 2 3; do tr -d '\r' <"$web/$number.head" | grep -i '^idempotency-key: '; done >"$box/keys"
    cat "$box/keys"
    [ "$(sort -u "$box/keys" | wc -l)" -eq 3 ] || die "two requests with the same key"
    [ "$(grep -c ': test-' "$box/keys")" -eq 2 ] || die "a key does not say that it is a test"
    body 'b["event_id"].startswith("test-")'
    # Nor may one that goes by the job.
    body 'b["job_id"].startswith("test-")'
}

test_webhook_tries_a_trial_once() {
    serve 503
    hand_over "url = $address" "instance = $instance" 'test = yes'
    began=$(date +%s)
    fails "$webhook" 'not delivered: the server answered HTTP 503'
    requests 1
    took_at_most 5
}

# The person who asked for it is waiting.
test_webhook_ends_a_trial_soon() {
    serve hang
    limit=$(sed -n 's/^    time_limit=\([0-9]*\)$/\1/p' "$webhook")
    [ "$limit" -le 25 ] || die "somebody waits too long"
    sed 's/^    time_limit=.*/    time_limit=3/' "$webhook" >"$box/short.sh"
    chmod 700 "$box/short.sh"
    hand_over "url = $address" "instance = $instance" 'test = yes'
    began=$(date +%s)
    fails "$box/short.sh" 'not delivered: curl error 28'
    requests 1
    took_at_most 10
}

test_webhook_does_not_let_a_trial_wait_for_a_delivery() {
    serve 200
    state=$user/.local/state/meeting-transcriber-hooks/webhook-$instance
    mkdir -p "$state"
    /usr/bin/perl -e 'open(L, ">", $ARGV[0]); flock(L, 2); open(R, ">", $ARGV[1]); sleep 5; open(R, ">", $ARGV[2])' \
        "$state/lock" "$box/locked" "$box/unlocked" &
    holder=$!
    until [ -e "$box/locked" ]; do sleep 0.1; done
    hand_over "url = $address" "instance = $instance" 'test = yes'
    works "$webhook"
    [ ! -e "$box/unlocked" ] || die "the trial waited"
    kill "$holder"
}
