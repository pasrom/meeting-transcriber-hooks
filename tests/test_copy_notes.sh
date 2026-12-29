# shellcheck shell=sh
# shellcheck disable=SC2154,SC2016 # set by run.sh and lib.sh; no $ in quotes is meant to expand

copy_notes=$repo/copy-notes/copy-notes.sh
copied=20260115_1100_weekly_planning_6f9619ff

test_copy_notes_copies_the_notes_under_their_name() {
    config copy-notes "folder = $dest"
    works "$copy_notes"
    holds 1
    same "$box/run/input/notes.md" "$dest/$copied.md"
}

test_copy_notes_copies_the_transcript_when_switched_on() {
    config copy-notes "folder = $dest" 'transcript = yes'
    works "$copy_notes"
    holds 2
    same "$box/run/input/transcript.txt" "$dest/$copied.txt"
}

test_copy_notes_refuses_a_switch_that_is_not_yes_or_no() {
    config copy-notes "folder = $dest" 'transcript = true'
    fails "$copy_notes" 'yes or no'
    holds 0
}

test_copy_notes_is_content_without_a_transcript() {
    use notes.finished-import
    config copy-notes "folder = $dest" 'transcript = yes'
    works "$copy_notes"
    holds 1
}

test_copy_notes_saves_the_notes_and_fails_when_a_transcript_has_no_copy() {
    swap '"input_path":"input/transcript.txt"' '"input_path":null'
    config copy-notes "folder = $dest" 'transcript = yes'
    fails "$copy_notes" 'made no copy of the transcript'
    holds 1
}

# Run Again after a failure half way: the notes, edited since, are not written twice.
test_copy_notes_goes_on_where_it_failed() {
    config copy-notes "folder = $dest" 'transcript = yes'
    mv "$box/run/input/transcript.txt" "$box/kept"
    fails "$copy_notes" 'the copy of the transcript is not there'
    printf 'edited\n' >"$dest/$copied.md"
    mv "$box/kept" "$box/run/input/transcript.txt"
    works "$copy_notes"
    holds 2
    [ "$(cat "$dest/$copied.md")" = edited ] || die "the edit is lost"
}

# "X 2.md" next to "X.txt" would look like two meetings.
test_copy_notes_gives_notes_and_transcript_the_same_number() {
    config copy-notes "folder = $dest" 'transcript = yes'
    printf 'mine\n' >"$dest/$copied.md"
    works "$copy_notes"
    holds 3
    same "$box/run/input/notes.md" "$dest/$copied 2.md"
    same "$box/run/input/transcript.txt" "$dest/$copied 2.txt"
    # And the other way round: 3 is taken for the transcript only.
    printf 'mine\n' >"$dest/$copied 3.txt"
    swap '"event_id":"6F' '"event_id":"7F'
    notes 'second result'
    works "$copy_notes"
    holds 6
    grep -qx 'second result' "$dest/$copied 4.md" || die "no notes with the number 4"
    same "$box/run/input/transcript.txt" "$dest/$copied 4.txt"
}

# The number has to outlast a run that failed between the two.
test_copy_notes_keeps_the_number_when_it_goes_on() {
    config copy-notes "folder = $dest" 'transcript = yes'
    printf 'mine\n' >"$dest/$copied.md"
    mv "$box/run/input/transcript.txt" "$box/kept"
    fails "$copy_notes" 'the copy of the transcript is not there'
    mv "$dest/$copied 2.md" "$dest/moved.md"
    mv "$box/kept" "$box/run/input/transcript.txt"
    works "$copy_notes"
    holds 3
    same "$box/run/input/transcript.txt" "$dest/$copied 2.txt"
}

# What an earlier version of the hook noted has no number in it.
test_copy_notes_goes_on_from_a_note_without_a_number() {
    config copy-notes "folder = $dest"
    works "$copy_notes"
    noted
    : >"$noted"
    config copy-notes "folder = $dest" 'transcript = yes'
    works "$copy_notes"
    same "$box/run/input/transcript.txt" "$dest/$copied.txt"
}

# noted: the file that says the notes are done, in $noted.
noted() {
    noted=$(find "$user/.local/state/meeting-transcriber-hooks/copy-notes" -type f ! -name lock)
    [ -f "$noted" ] || die "not one note"
}

# What is in it can come from anywhere, and becomes part of a path.
test_copy_notes_takes_only_a_number_from_its_note() {
    config copy-notes "folder = $dest"
    works "$copy_notes"
    noted
    config copy-notes "folder = $dest" 'transcript = yes'
    round=0
    for content in '2/../../x' /../x 0 02 100 -1 1+1 'a[$(touch ran)]' '2 3' ' '; do
        round=$((round + 1))
        mv "$user/.local" "$box/state"
        mkdir -p "$(dirname "$noted")"
        printf '%s' "$content" >"$noted"
        printf 'content %s\n' "$content"
        works "$copy_notes"
        same "$box/run/input/transcript.txt" "$dest/$copied.txt"
        holds 2
        mv "$dest/$copied.txt" "$box/transcript.$round"
        mv "$user/.local" "$box/state.$round"
        mv "$box/state" "$user/.local"
    done
    [ -z "$(find "$box" -name ran)" ] || die "the content was run"
    printf 99 >"$noted"
    works "$copy_notes"
    same "$box/run/input/transcript.txt" "$dest/$copied 99.txt"
}

# A file the app did not make a copy of is not even compared.
test_copy_notes_does_not_compare_an_unchecked_transcript() {
    config copy-notes "folder = $dest" 'transcript = yes'
    printf 'elsewhere\n' >"$box/run/elsewhere.txt"
    printf 'elsewhere\n' >"$dest/$copied.txt"
    swap 'input/transcript.txt' 'elsewhere.txt'
    fails "$copy_notes" 'the copy of the transcript is not in the folder input'
    holds 2
    same "$box/run/input/notes.md" "$dest/$copied 2.md"
}

test_copy_notes_keeps_notes_and_a_markdown_transcript_together() {
    config copy-notes "folder = $dest" 'transcript = yes'
    # Two names that differ in more than capital letters, which a Mac does not tell apart.
    for meeting in first second; do
        if [ "$meeting" = first ]; then ending=md; else ending=MD; fi
        cp -f "$box/run/input/transcript.txt" "$box/run/input/transcript.$ending"
        use notes.finished
        swap 'input/transcript.txt' "input/transcript.$ending"
        swap '"event_id":"6F' "\"event_id\":\"$ending"
        swap 20260115_1100 "$meeting"
        works "$copy_notes"
        same "$box/run/input/transcript.txt" "$dest/${meeting}_weekly_planning_6f9619ff.txt"
    done
    holds 4
}

# The ending of a transcript can be anything a file picked in the app had.
test_copy_notes_does_not_take_over_an_odd_ending() {
    swap 'input/transcript.txt' 'input/transcript.a b'
    mv "$box/run/input/transcript.txt" "$box/run/input/transcript.a b"
    config copy-notes "folder = $dest" 'transcript = yes'
    works "$copy_notes"
    [ -f "$dest/$copied.txt" ] || die "no file with the usual ending"
}
