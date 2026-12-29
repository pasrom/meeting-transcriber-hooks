# shellcheck shell=sh
# shellcheck disable=SC2154 # set by run.sh and lib.sh

obsidian=$repo/obsidian/obsidian.sh

test_obsidian_writes_front_matter_and_the_notes() {
    config obsidian "folder = $dest"
    works "$obsidian"
    holds 1
    {
        printf -- '---\ntitle: "Weekly planning"\ndate: 2026-01-15\n'
        printf 'source: "Meeting Transcriber"\n---\n\n'
        cat "$box/run/input/notes.md"
    } >"$box/expected"
    same "$box/expected" "$dest/2026-01-15 Weekly planning.md"
}

test_obsidian_names_a_meeting_without_a_title() {
    use notes.finished-import
    config obsidian "folder = $dest"
    works "$obsidian"
    grep -qx 'title: "Meeting"' "$dest/2026-01-15 Meeting.md" || die "no title"
}

# 10:30 UTC on the 15th is still the 14th in one place and already the 16th in another.
test_obsidian_uses_the_local_day_of_the_recording() {
    config obsidian "folder = $dest"
    swap 'T10:00:03.112Z' 'T10:30:03.112Z'
    # shellcheck disable=SC2034 # read by start
    zone=Pacific/Pago_Pago
    works "$obsidian"
    [ -f "$dest/2026-01-14 Weekly planning.md" ] || die "not the day in Pago Pago"
    swap '"event_id":"6F' '"event_id":"7F'
    # shellcheck disable=SC2034
    zone=Pacific/Kiritimati
    works "$obsidian"
    [ -f "$dest/2026-01-16 Weekly planning.md" ] || die "not the day in Kiritimati"
}

# A double-quoted YAML string is read here as the JSON string it also is.
test_obsidian_front_matter_survives_a_hostile_title() {
    config obsidian "folder = $dest"
    title '"a \"b\" \\ c: d #e\n---\nsource: x\u0085y\u2028z\u0001 👩‍💻"'
    works "$obsidian"
    file=$(find "$dest" -type f)
    [ "$(sed -n 5p "$file")" = --- ] || die "the front matter has another length"
    sed -n 's/^title: //p' "$file" >"$box/title.json"
    /usr/bin/python3 -I - "$box/title.json" <<'EOF'
import json, sys
got = json.loads(open(sys.argv[1], encoding="utf-8").read())
want = 'a "b" \\ c: d #e --- source: x y z 👩‍💻'
sys.exit(None if got == want else f"got {ascii(got)}")
EOF
}

# With "Add YAML frontmatter" the app puts a block of its own above the notes.
test_obsidian_adds_to_the_front_matter_of_the_app() {
    config obsidian "folder = $dest"
    fields='date: 2026-01-14
start: "23:05"
duration_minutes: 45
app: "a \"b\": c \\ --- #"
speakers:
  - "Speaker A"
  - "Speaker: B"'
    notes "$(printf -- '---\n%s\n---\n\n# Notes\n\n---\n\ntitle: no key' "$fields")"
    works "$obsidian"
    {
        printf -- '---\ntitle: "Weekly planning"\nsource: "Meeting Transcriber"\n'
        printf '%s\n---\n\n# Notes\n\n---\n\ntitle: no key\n' "$fields"
    } >"$box/expected"
    same "$box/expected" "$dest/2026-01-15 Weekly planning.md"
}

test_obsidian_knows_front_matter_with_windows_line_ends() {
    config obsidian "folder = $dest"
    notes "$(printf -- '---\r\ndate: 2026-01-14\r\ntags:\r\n\r\n---\r\nText\r')"
    works "$obsidian"
    {
        printf -- '---\r\ntitle: "Weekly planning"\r\nsource: "Meeting Transcriber"\r\n'
        printf 'date: 2026-01-14\r\ntags:\r\n\r\n---\r\nText\r\n'
    } >"$box/expected"
    same "$box/expected" "$dest/2026-01-15 Weekly planning.md"
}

test_obsidian_adds_a_date_when_the_app_knew_none() {
    config obsidian "folder = $dest"
    notes "$(printf -- '---\nduration_minutes: 2\n---\n\n# Notes')"
    works "$obsidian"
    {
        printf -- '---\ntitle: "Weekly planning"\ndate: 2026-01-15\n'
        printf 'source: "Meeting Transcriber"\nduration_minutes: 2\n---\n\n# Notes\n'
    } >"$box/expected"
    same "$box/expected" "$dest/2026-01-15 Weekly planning.md"
}

# A template of the user can ask for front matter too. A key twice would break it.
test_obsidian_adds_no_key_twice() {
    config obsidian "folder = $dest"
    text=$(printf -- '---\ntitle: Mine\n"source": Mine\ntags: [a]\ndate: 2020-01-01\n---\nText')
    notes "$text"
    works "$obsidian"
    [ "$(cat "$dest/2026-01-15 Weekly planning.md")" = "$text" ] || die "changed"
}

# A line at the top of the notes is no front matter.
test_obsidian_does_not_take_a_line_for_front_matter() {
    config obsidian "folder = $dest"
    count=0
    for text in '---\nSome text\n---\nMore' '---\nkey: never closed' '---\n\n---\nText' \
        'Text\n---\nkey: x\n---'; do
        count=$((count + 1))
        use notes.finished
        swap '"event_id":"6F' "\"event_id\":\"$count"
        title "\"Test $count\""
        # shellcheck disable=SC2059 # the text has the line breaks
        notes "$(printf -- "$text")"
        works "$obsidian"
        {
            printf -- '---\ntitle: "Test %s"\ndate: 2026-01-15\n' "$count"
            printf 'source: "Meeting Transcriber"\n---\n\n'
            cat "$box/run/input/notes.md"
        } >"$box/expected"
        same "$box/expected" "$dest/2026-01-15 Test $count.md"
    done
}

test_obsidian_refuses_a_time_it_cannot_read() {
    config obsidian "folder = $dest"
    swap '"started_at":"2026-01-15T10:00:03.112Z"' '"started_at":"yesterday"'
    fails "$obsidian" 'time'
    holds 0
}
