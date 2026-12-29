# webhook

Sends a finished meeting to a web address of yours, as an HTTP POST with JSON.

- **Events:** `notes.finished`, `recording.finished`, or both. With both you get two
  requests for a meeting
- **Needs:** nothing that macOS does not have
- **Leaves the Mac:** what the next section lists, to the address in the settings and to
  no other. Redirects are not followed

## What is sent

```json
{
  "payload_version": "1",
  "hook_api_version": "0.1.0",
  "event": "notes.finished",
  "event_id": "6F9619FF-8B86-4D01-B42D-00CF4FC964FF:notes.finished",
  "occurred_at": "2026-01-15T10:52:40.501Z",
  "job_id": "6F9619FF-8B86-4D01-B42D-00CF4FC964FF",
  "meeting": {"title": "Weekly planning"},
  "capture": {
    "started_at": "2026-01-15T10:00:03.112Z",
    "ended_at": "2026-01-15T10:46:02.871Z"
  },
  "recording": null,
  "notes": null,
  "transcript": null
}
```

- The names mean what they mean in the app's
  [`docs/hooks.md`](https://github.com/pasrom/meeting-transcriber/blob/main/docs/hooks.md),
  and `null` does too. **A title can hold names of people.**
- `recording` is `{"app_name": "...", "mode": "..."}` for `recording.finished`, and null
  otherwise.
- `notes` and `transcript` are null until you switch them on. Then they are
  `{"text": "..."}` for `notes.finished`, **with everything that was written down**. Only
  the last line feed is left out, and the ASCII control characters below U+0020 other than
  tab, line feed and carriage return. The text is null when there is no file or the app
  made no copy for the hook, and an empty string when the file is empty.
- **The notes hold the full transcript** unless **Include full transcript** is off in the
  app, under **Settings → Meeting Notes**. `notes = yes` then sends it even with
  `transcript = no`.
- A test started in the app, with this hook as one the app brings with it, also has
  `"test": true`. Its title is "Test from Meeting Transcriber", `notes` and `transcript` are
  null, and `event_id` and `job_id` are its own and start with `test-`. Everything else is as
  the app sent it. Without a test there is no `test`.
- Audio is never sent. The list of participants and the places of files on your Mac are
  never sent as fields of their own. **But nothing is taken out of the texts of notes and
  transcript to protect anybody: they usually hold names** and whatever else was said or
  written.

Headers: `Content-Type: application/json`, `Idempotency-Key` with the `event_id`, and
`Authorization: Bearer <secret>` if you set a secret.

## Install

Copy the script as the [main README](../README.md#install) shows, with `webhook` for
`copy-notes`, then write the settings:

```sh
mkdir -p ~/.config/meeting-transcriber-hooks
cat > ~/.config/meeting-transcriber-hooks/webhook.conf <<'EOF'
url = REPLACE-ME
# secret_keychain = meeting-transcriber-webhook
# The notes hold the full transcript, unless "Include full transcript" is off in the
# app. "notes = yes" then sends it even with "transcript = no".
notes = no
transcript = no
EOF
chmod 600 ~/.config/meeting-transcriber-hooks/webhook.conf
```

Then write your address, starting with `https://`, in the place of `REPLACE-ME`. Until
then the hook refuses to run and sends nothing.
[Try it](../README.md#try-it-without-a-meeting) without the secret first. When the
request arrives where it should, add the secret and take away the `# ` in front of
`secret_keychain`. Every try has an `event_id` of its own that starts with `test-`, so you
can repeat it, and the receiver can tell it from a meeting.

| Name | Meaning |
|---|---|
| `url` | Starts with `https://`. `http://` only for `localhost`, `127.0.0.1` and `[::1]` |
| `secret_keychain` | The name of a Keychain entry that holds the secret |
| `secret_file` | Or a file that holds it, one line, `chmod 600`. Starts with `/` or `~/`. Keep it in a local folder of your own [without extra access rules](../README.md#settings) |
| `notes` | `yes` sends the text of the notes, **with the full transcript in it** unless **Include full transcript** is off in the app. `no` if left out |
| `transcript` | `yes` sends the text of the separate transcript. `no` if left out |

A secret is optional, and it is never in the file with the settings. This puts one into
the Keychain and asks for it, so it does not end up in the history of your shell:

```sh
security add-generic-password -a "$USER" -s meeting-transcriber-webhook -w
```

Use this command, because the hook reads the entry with `security`, and an entry made
with it trusts it. For another entry, macOS asks at the first meeting, in the name of
"security", and the hook waits for your answer. If you deny it, the hook fails with the
same message as for an entry that is not there: it cannot tell the two apart.

## Delivery

This is about meetings. A test started in the app is sent once, waits up to 25 seconds for
the answer, and is not remembered. A hook the app brings with it remembers what it has sent for each
[`instance`](../README.md#how-the-app-starts-a-built-in-hook).

- An answer of 2xx means it arrived. After that the same event is not sent again.
- No connection, no answer, 408, 425, 429 and 5xx: up to eight tries within ten
  minutes, the time the app gives a hook. A `Retry-After` in the answer is not read.
- A try ends after 10 seconds without a connection and after 30 seconds in which nothing
  moves, so the server should answer within that time. A long transcript on a slow line
  may take as long as it needs, up to those ten minutes.
- Every other answer fails at once.
- After a failure, use *Run Again* in the app. The app forgets failed runs when it
  quits, so a server that is down for longer misses meetings.
- *Run Again* uses the settings and files as they are now. **A changed address or
  `notes = yes` then also applies to the older meetings** in the list.
- A request can arrive twice, when the answer to the first got lost. Such requests have
  the same `Idempotency-Key`.
