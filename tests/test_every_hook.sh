# shellcheck shell=sh
# shellcheck disable=SC2154 # set by run.sh and lib.sh
# What every hook has to fulfil. A new hook is added to $hooks and to setup.

hooks='copy-notes obsidian webhook'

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

test_every_hook_is_in_the_list_and_can_be_started() {
    for script in "$repo"/*/*.sh; do
        folder=$(dirname "$script")
        [ "$folder" != "$tests" ] || continue
        hook=$(basename "$folder")
        case " $hooks " in *" $hook "*) ;; *) die "$hook is not in the list" ;; esac
    done
    for hook in $hooks; do
        script=$repo/$hook/$hook.sh
        [ "$(stat -f %Lp "$script")" = 755 ] || die "$hook: mode is not 755"
        [ "$(head -n 1 "$script")" = '#!/bin/sh' ] || die "$hook: first line"
        [ -s "$repo/$hook/README.md" ] || die "$hook: no README"
    done
}

# Each hook is one file, so the lines they share exist several times.
test_shared_lines_are_the_same_in_every_hook() {
    for block in common files; do
        first=
        count=0
        for hook in $hooks; do
            sed -n "/^# --- $block/,/^# --- end of $block/p" "$repo/$hook/$hook.sh" >"$box/$block-$hook"
            [ -s "$box/$block-$hook" ] || continue
            count=$((count + 1))
            [ -n "$first" ] || first=$box/$block-$hook
            same "$first" "$box/$block-$hook"
        done
        [ "$count" -ge 2 ] || die "the block $block is in $count hooks"
    done
}

test_an_unknown_event_is_ignored() {
    swap '"event":"notes.finished"' '"event":"transcript.finished"'
    for hook in $hooks; do
        setup "$hook"
        works "$program"
        did_nothing
    done
}

test_unknown_fields_are_ignored() {
    swap '{"capture"' '{"added_later":{"a":[1,null]},"capture"'
    for hook in copy-notes obsidian; do
        setup "$hook"
        works "$program"
    done
    holds 2
}

test_another_contract_version_is_refused() {
    swap '"hook_api_version":"0.1.0"' '"hook_api_version":"0.2.0"'
    for hook in $hooks; do
        setup "$hook"
        fails "$program" 'made for hook_api_version 0.1'
        did_nothing
    done
}

test_a_later_patch_version_is_accepted() {
    swap '"hook_api_version":"0.1.0"' '"hook_api_version":"0.1.7"'
    for hook in copy-notes obsidian; do
        setup "$hook"
        works "$program"
    done
    holds 2
}

test_input_that_is_no_event_fails() {
    for text in '' garbage '{"event":"notes.finished"' '{"hook_api_version":"0.1.0"}'; do
        printf '%s' "$text" >"$event"
        for hook in $hooks; do
            setup "$hook"
            fails "$program" 'no event'
            did_nothing
        done
    done
}

test_an_event_without_an_id_fails() {
    swap '"event_id":"6F9619FF-8B86-4D01-B42D-00CF4FC964FF:notes.finished"' '"event_id":null'
    for hook in $hooks; do
        setup "$hook"
        fails "$program" 'no event_id'
        did_nothing
    done
}

test_missing_settings_fail_and_name_the_file() {
    for hook in $hooks; do
        fails "$repo/$hook/$hook.sh" "/.config/meeting-transcriber-hooks/$hook.conf"
        did_nothing
    done
}

test_settings_others_can_read_are_refused() {
    for hook in $hooks; do
        setup "$hook"
        chmod 644 "$configs/$hook.conf"
        fails "$program" 'chmod 600'
        did_nothing
    done
}

test_an_unknown_setting_is_refused() {
    for hook in $hooks; do
        setup "$hook"
        printf 'transcirpt = yes\n' >>"$configs/$hook.conf"
        fails "$program" 'line 2'
        did_nothing
    done
}

test_a_line_that_is_no_setting_is_refused() {
    for hook in $hooks; do
        setup "$hook"
        printf '\n# a comment\nfolder\n' >>"$configs/$hook.conf"
        fails "$program" 'line 4 of the settings is not like'
        did_nothing
    done
}

test_a_copy_outside_of_input_is_refused() {
    mkdir "$box/run/input/sub"
    for place in "$box/run/notes.md" "$box/notes.md" "$box/run/input/sub/notes.md"; do
        printf 'elsewhere\n' >"$place"
    done
    config webhook 'url = http://127.0.0.1:9/' 'notes = yes'
    for name in notes.md ../notes.md "$box/notes.md" input/sub/notes.md input/../notes.md \
        input/./notes.md input/.. input/; do
        use notes.finished
        swap '"input_path":"input/notes.md"' "\"input_path\":\"$name\""
        for hook in $hooks; do
            [ "$hook" = webhook ] || setup "$hook"
            fails "$repo/$hook/$hook.sh" 'not in the folder input'
            holds 0
        done
    done
}

test_a_link_in_place_of_a_copy_is_refused() {
    mv "$box/run/input/notes.md" "$box/notes.md"
    ln -s "$box/notes.md" "$box/run/input/notes.md"
    config webhook 'url = http://127.0.0.1:9/' 'notes = yes'
    for hook in $hooks; do
        [ "$hook" = webhook ] || setup "$hook"
        fails "$repo/$hook/$hook.sh" 'the copy of the notes is not there'
        holds 0
    done
}

test_a_missing_perl_is_explained() {
    setup copy-notes
    without_perl "$program"
    fails "$program" 'perl is missing'
    holds 0
}

test_quotes_around_a_value_are_explained() {
    for value in "\"$dest\"" "'$dest'"; do
        config copy-notes "folder = $value"
        fails "$repo/copy-notes/copy-notes.sh" 'line 1 of the settings has quotes around the value'
    done
}

test_a_comment_after_a_value_is_explained() {
    for line in "folder = $dest # here" 'folder = ~/dest # here' 'folder = dest # here'; do
        config copy-notes "$line"
        fails "$repo/copy-notes/copy-notes.sh" 'a comment needs a line of its own'
    done
    config copy-notes "folder = $dest" 'transcript = yes # both'
    fails "$repo/copy-notes/copy-notes.sh" 'a comment needs a line of its own'
    config webhook 'url = https://example.com/ # mine'
    fails "$repo/webhook/webhook.sh" 'a comment needs a line of its own'
    # It is no comment when the folder is called that.
    mkdir "$dest/a # b"
    config copy-notes "folder = $dest/a # b"
    works "$repo/copy-notes/copy-notes.sh"
}

test_a_byte_order_mark_is_explained() {
    printf '\357\273\277folder = %s\n' "$dest" >"$configs/copy-notes.conf"
    fails "$repo/copy-notes/copy-notes.sh" 'byte order mark'
}

# Somebody will copy a sample as it is, and it must not send anything anywhere.
test_no_sample_setting_names_a_real_address() {
    if grep -rnE '^[#[:space:]]*url[[:space:]]*=.*example\.' "$repo" --include='*.md' --include='*.conf*'; then
        die "a sample setting names a real address"
    fi
}

# The settings are data. A shell that read them as code would run this.
test_settings_are_not_run() {
    # shellcheck disable=SC2016
    config copy-notes "folder = $dest" 'transcript = $(touch "$HOME/ran")`touch "$HOME/ran"`'
    fails "$repo/copy-notes/copy-notes.sh" 'yes or no'
    [ ! -e "$user/ran" ] || die "the settings were run"
}

test_settings_may_have_comments_blank_lines_and_windows_line_ends() {
    # shellcheck disable=SC2088 # the hook expands it
    printf '# where\r\n\r\n  folder  =  ~/dest  \r\ntranscript=no' >"$configs/copy-notes.conf"
    works "$repo/copy-notes/copy-notes.sh"
    holds 1
}
