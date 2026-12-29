# shellcheck shell=sh
# shellcheck disable=SC2154,SC2034,SC2016 # set by run.sh and lib.sh, or read there; no $ in quotes is meant to expand
# What the hooks that write files have to fulfil.

file_hooks='copy-notes obsidian'

# prepare HOOK: a new destination, and $first, the name the hook gives the sample.
prepare() {
    program=$repo/$1/$1.sh
    dest=$user/dest-$1
    mkdir "$dest"
    config "$1" "folder = $dest"
    case $1 in
    copy-notes) first='20260115_1100_weekly_planning_6f9619ff' ;;
    obsidian) first='2026-01-15 Weekly planning' ;;
    esac
}

# The hook has no note of any event any more.
forget() { mv "$user/.local" "$box/forgotten-$hook"; }

test_files_are_private_and_can_be_changed() {
    for hook in $file_hooks; do
        prepare "$hook"
        works "$program"
        [ "$(stat -f %Lp "$dest/$first.md")" = 600 ] || die "$hook: mode"
    done
}

test_the_same_event_again_changes_nothing() {
    for hook in $file_hooks; do
        prepare "$hook"
        works "$program"
        printf 'edited by hand\n' >"$dest/$first.md"
        works "$program"
        holds 1
        [ "$(cat "$dest/$first.md")" = 'edited by hand' ] || die "$hook: the edit is lost"
        mv "$dest/$first.md" "$dest/moved.md"
        works "$program"
        holds 1
    done
}

# The Mac went down after the file was written and before that was noted.
test_a_finished_file_is_recognised_without_a_note_of_it() {
    for hook in $file_hooks; do
        prepare "$hook"
        works "$program"
        forget
        works "$program"
        holds 1
    done
}

# The same job can have another result later: another event_id, the same path.
test_another_result_with_the_same_name_gets_a_file_of_its_own() {
    for hook in $file_hooks; do
        prepare "$hook"
        use notes.finished
        notes 'first result'
        works "$program"
        swap '"event_id":"6F' '"event_id":"7F'
        notes 'second result'
        works "$program"
        holds 2
        grep -qx 'first result' "$dest/$first.md" || die "$hook: the first file changed"
        grep -qx 'second result' "$dest/$first 2.md" || die "$hook: no second file"
    done
}

test_a_file_of_somebody_else_is_not_overwritten() {
    for hook in $file_hooks; do
        prepare "$hook"
        printf 'mine\n' >"$dest/$first.md"
        works "$program"
        [ "$(cat "$dest/$first.md")" = mine ] || die "$hook: overwritten"
        grep -q CANARY-NOTES "$dest/$first 2.md" || die "$hook: no second file"
    done
}

test_a_link_at_the_destination_is_not_followed() {
    for hook in $file_hooks; do
        prepare "$hook"
        printf 'target\n' >"$box/target"
        mkdir -p "$box/folder"
        ln -s "$box/target" "$dest/$first.md"
        ln -s "$box/nowhere" "$dest/$first 2.md"
        ln -s "$box/folder" "$dest/$first 3.md"
        ln -s /dev/null "$dest/$first 4.md"
        works "$program"
        [ "$(cat "$box/target")" = target ] || die "$hook: wrote through a link"
        [ ! -e "$box/nowhere" ] || die "$hook: created a file through a link"
        [ -z "$(ls -A "$box/folder")" ] || die "$hook: wrote into a linked folder"
        grep -q CANARY-NOTES "$dest/$first 5.md" || die "$hook: no file of its own"
    done
}

# Equal content does not make a link the hook's own file.
test_a_link_to_equal_content_does_not_count_as_done() {
    for hook in $file_hooks; do
        prepare "$hook"
        works "$program"
        mv "$dest/$first.md" "$box/$hook.elsewhere"
        ln -s "$box/$hook.elsewhere" "$dest/$first.md"
        forget
        works "$program"
        [ -f "$dest/$first 2.md" ] || die "$hook: took the link for its file"
    done
}

# Something appears at the destination after the hook has looked and before it writes.
test_what_appears_in_the_last_moment_is_not_touched() {
    for hook in $file_hooks; do
        # shellcheck disable=SC2016 # $2 is the one of create()
        for plant in 'printf "theirs\n" >"$2"' 'ln -s "$TMPDIR/../nowhere" "$2"' 'ln -s /dev/null "$2"'; do
            prepare "$hook"
            in_create "$program" "[ -e \"$box/planted\" ] || { touch \"$box/planted\"; $plant; }"
            works "$program"
            grep -q CANARY-NOTES "$dest/$first 2.md" || die "$hook: no file of its own"
            [ -L "$dest/$first.md" ] || [ "$(cat "$dest/$first.md")" = theirs ] || die "$hook: overwritten"
            [ ! -e "$box/nowhere" ] || die "$hook: wrote through a link"
            rm -f "$box/planted"
            round=$((${round:-0} + 1))
            mv "$dest" "$box/seen.$round"
            mv "$user/.local" "$box/state.$round"
        done
    done
}

# doubting PROGRAM LINE: a copy of a hook in $program whose first look at the file it has
# just opened goes wrong, after LINE has run.
doubting() {
    program=$box/doubting.sh
    line="    if [ ! -e '$box/doubted' ]; then touch '$box/doubted'; $2; discard \"\$2\"; exit 1; fi" \
        awk '$0 == "    case $(stat -f %HT <&3) in" { print ENVIRON["line"] } { print }' "$1" >"$program"
    chmod 700 "$program"
    if cmp -s "$1" "$program"; then die "nothing was added"; fi
}

test_giving_up_leaves_no_empty_file() {
    for hook in $file_hooks; do
        prepare "$hook"
        doubting "$program" :
        fails "$program" 'cannot write'
        holds 0
        works "$program"
        holds 1
        mv "$box/doubted" "$box/doubted-$hook"
    done
}

# Between opening and giving up, somebody has put another file in the place of ours.
test_giving_up_does_not_remove_the_file_of_somebody_else() {
    for hook in $file_hooks; do
        prepare "$hook"
        doubting "$program" "mv \"\$2\" '$box/ours-$hook'; printf 'theirs\\n' >\"\$2\""
        works "$program"
        [ "$(cat "$dest/$first.md")" = theirs ] || die "$hook: removed or changed"
        grep -q CANARY-NOTES "$dest/$first 2.md" || die "$hook: no file of its own"
        mv "$box/doubted" "$box/doubted-$hook"
    done
}

# The hook was added twice, through a link for example.
test_the_same_event_twice_at_once_gives_one_file() {
    for hook in $file_hooks; do
        prepare "$hook"
        original=$program
        in_create "$original" 'sleep 2'
        (
            side=-second
            start "$program"
        ) &
        other=$!
        sleep 1
        works "$original"
        wait "$other" || die "$hook: the first run failed"
        holds 1
    done
}

test_a_killed_run_does_not_keep_the_next_one_out() {
    for hook in $file_hooks; do
        prepare "$hook"
        original=$program
        in_create "$original" 'sleep 2'
        (
            side=-second
            start "$program"
        ) &
        other=$!
        sleep 1
        kill -KILL "$other"
        wait "$other" || true
        works "$original"
        holds 1
    done
}

test_a_folder_that_cannot_be_written_fails_and_the_next_run_works() {
    for hook in $file_hooks; do
        prepare "$hook"
        use notes.finished
        title '"CANARY-TITLE"'
        swap '_weekly_planning_' '_CANARY-TITLE_'
        chmod 500 "$dest"
        fails "$program" 'cannot write'
        chmod 700 "$dest"
        works "$program"
        holds 1
    done
}

test_a_folder_that_is_not_there_fails_and_is_not_made() {
    for hook in $file_hooks; do
        prepare "$hook"
        rmdir "$dest"
        fails "$program" 'folder that is not there'
        [ ! -e "$dest" ] || die "$hook: made the folder"
    done
}

test_the_folder_must_be_absolute() {
    for hook in $file_hooks; do
        prepare "$hook"
        for folder in input ../x '~other/x' ''; do
            config "$hook" "folder = $folder"
            fails "$program" "has to start with / or ~/"
        done
    done
}

test_a_copy_that_is_not_there_fails() {
    mv "$box/run/input/notes.md" "$box/notes.md"
    title '"CANARY-TITLE"'
    for hook in $file_hooks; do
        prepare "$hook"
        fails "$program" 'the copy of the notes is not there'
        holds 0
    done
}

test_notes_without_a_copy_fail() {
    swap '"input_path":"input/notes.md"' '"input_path":null'
    for hook in $file_hooks; do
        prepare "$hook"
        fails "$program" 'made no copy of the notes'
        holds 0
    done
}

test_an_import_with_null_fields_works() {
    use notes.finished-import
    for hook in $file_hooks; do
        prepare "$hook"
        works "$program"
        holds 1
    done
}

test_a_recording_event_is_ignored() {
    for hook in $file_hooks; do
        prepare "$hook"
        for sample in recording.finished recording.finished-record-only; do
            use "$sample"
            works "$program"
            holds 0
        done
    done
}

# Each line is the inside of a JSON string.
hostile_names() {
    cat <<'EOF'
quote \" and ' and `touch ran` and $(touch ran) ; touch ran
line\nbreak\r\nand\ttab
a/b/../../../../etc/passwd
../../escape
..
.
...
///
-rf
--help
.hidden
back\\slash C:\\x
star * and ? and [a] # ^ | < >
%s %n %d
nel\u0085ls\u2028ps\u2029rlo\u202eend
\u0001\u007f
   
~
EOF
    long=$(printf '%0300d' 0)
    printf '%s\n' "$long"
    printf '%s\n' "$long" | sed 's/0/👩‍💻/g'
    printf 'a%s\n' "$long" | sed 's/0/é/g'
    printf '👩‍💻 Größe 会議\n'
}

test_hostile_titles_and_names_give_one_plain_file_each() {
    hostile_names >"$box/names"
    for hook in $file_hooks; do
        prepare "$hook"
        count=0
        while IFS= read -r name; do
            count=$((count + 1))
            notes "result $count"
            use notes.finished
            title "\"$name\""
            swap '20260115_1100_weekly_planning_6f9619ff' "$name"
            swap '"event_id":"6F9619FF' "\"event_id\":\"$count"
            printf 'name %s: %s\n' "$count" "$name"
            works "$program"
            holds "$count"
        done <"$box/names"
        [ "$count" -eq 22 ] || die "$count names"
        (cd "$dest" && ls -A) >"$box/listing"
        [ "$(wc -l <"$box/listing")" -eq "$count" ] || die "$hook: a name has a line break"
        if grep -E '^[-. ]' "$box/listing"; then die "$hook: hidden, or looks like an option"; fi
        if LC_ALL=C grep -E '[]["\\:*?<>|#^]|[[:cntrl:]]' "$box/listing"; then die "$hook: unsafe character"; fi
        if LC_ALL=C grep -E "$(printf '\302\205|\342\200[\250-\256]')" "$box/listing"; then die "$hook: line separator"; fi
        if grep -vE '[^ .]\.md$' "$box/listing"; then die "$hook: ending"; fi
        # Not to /dev/null, where iconv fails for some valid texts.
        iconv -f UTF-8 -t UTF-8 "$box/listing" >"$box/checked" || die "$hook: a character was cut in two"
        [ -z "$(find "$box" -name ran)" ] || die "$hook: a title was run"
        [ "$(find "$box/run" -type f | wc -l)" -eq 2 ] || die "$hook: wrote into the working folder"
    done
    [ "$(find "$box" -name '*.md' | wc -l)" -eq "$((2 * count + 1))" ] || die "a file elsewhere"
}

# A disk that hangs can keep a program of a killed run for a long time, at the comparison
# with a file that is there, at the write or at the question what kind of disk it is.
test_a_killed_run_that_hangs_at_the_destination_leaves_no_lock() {
    printf '#!/bin/sh\nsleep 20\n' >"$box/hangs"
    chmod 700 "$box/hangs"
    for hook in $file_hooks; do
        for place in 'cmp -s' 'cat "$1" >&3' 'df -P'; do
            prepare "$hook"
            [ "$place" != 'cmp -s' ] || printf 'theirs\n' >"$dest/$first.md"
            # df is asked after a write that failed.
            [ "$place" != 'df -P' ] || chmod 500 "$dest"
            found=$place with="$box/hangs ${place#* }" awk '
                i = index($0, ENVIRON["found"]) {
                    $0 = substr($0, 1, i - 1) ENVIRON["with"] substr($0, i + length(ENVIRON["found"]))
                }
                { print }' "$program" >"$box/hangs.sh"
            chmod 700 "$box/hangs.sh"
            if cmp -s "$program" "$box/hangs.sh"; then die "nothing was replaced"; fi
            (
                side=-second
                start "$box/hangs.sh"
            ) &
            other=$!
            sleep 2
            kill -KILL "$other"
            wait "$other" || true
            chmod 700 "$dest"
            began=$(date +%s)
            works "$program"
            [ "$(($(date +%s) - began))" -le 8 ] || die "$hook: waited for the killed run at $place"
            round=$((${round:-0} + 1))
            mv "$dest" "$box/seen.$round"
            mv "$user/.local" "$box/state.$round"
        done
    done
}

# with_df TEXT: a copy of the hook in $program for which df says that the folder is on TEXT.
with_df() {
    printf '#!/bin/sh\necho "Filesystem 512-blocks Used Available Capacity Mounted on"\necho "%s 8 4 4 50%% /x"\n' \
        "$1" >"$box/df"
    chmod 700 "$box/df"
    sed "s|df -P|$box/df -P|" "$repo/$hook/$hook.sh" >"$box/with-df.sh"
    chmod 700 "$box/with-df.sh"
    program=$box/with-df.sh
    if cmp -s "$repo/$hook/$hook.sh" "$program"; then die "nothing was replaced"; fi
}

test_a_network_volume_that_refuses_is_named() {
    for hook in $file_hooks; do
        prepare "$hook"
        chmod 500 "$dest"
        for source in //me@server.local/share server.local:/share https://server.local/dav/; do
            with_df "$source"
            fails "$program" 'cannot write into the folder: it is on a network volume'
            if grep -q 'server\.local' "$box/err"; then die "$hook: names the server"; fi
        done
        with_df /dev/disk3s5
        fails "$program" 'is the disk full'
        # The real df, for a folder on this Mac.
        fails "$repo/$hook/$hook.sh" 'is the disk full'
    done
}
