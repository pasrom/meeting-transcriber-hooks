# shellcheck shell=sh
# shellcheck disable=SC2154 # set by run.sh and lib.sh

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

# The ending of a transcript can be anything a file picked in the app had.
test_copy_notes_does_not_take_over_an_odd_ending() {
    swap 'input/transcript.txt' 'input/transcript.a b'
    mv "$box/run/input/transcript.txt" "$box/run/input/transcript.a b"
    config copy-notes "folder = $dest" 'transcript = yes'
    works "$copy_notes"
    [ -f "$dest/$copied.txt" ] || die "no file with the usual ending"
}
