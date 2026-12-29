# Meeting Transcriber hooks

Ready-made hooks for [Meeting Transcriber](https://github.com/pasrom/meeting-transcriber),
a macOS app that records and transcribes meetings. A hook is a program the app
starts when a recording or its notes are finished. With hooks, connections to other
programs live here, and the app stays small.

| Hook | What it does | What leaves the Mac |
|---|---|---|
| [copy-notes](copy-notes/) | Copies the notes, and by choice the transcript, into a folder | Nothing |
| [obsidian](obsidian/) | Puts the notes into a folder of an Obsidian vault, with front matter | Nothing |
| [webhook](webhook/) | Sends a finished meeting to a web address of yours | Title, times, the name of the recorded app, and the app's numbers for event and job (`event_id`, `job_id`). The text of the notes, which can hold the full transcript, and of the transcript only if you switch it on |

"Nothing" is about the hook itself. If the folder is synchronised, by iCloud Drive
for example, that service gets the files.

## Trust

**A hook runs with the rights of your user account.** It can read and change what you
can. Read a script before you add it: each hook here is one file of plain shell, and
its README says what it does. Do the same with every new version.

Nothing here downloads or updates itself.

## What you need

- Meeting Transcriber 0.12.0 or later from Homebrew or the DMG. The App Store build
  has no hooks.
- Nothing else: the hooks use what comes with macOS.

The hooks are made for `hook_api_version` 0.1, described in the app's
[`docs/hooks.md`](https://github.com/pasrom/meeting-transcriber/blob/main/docs/hooks.md).
If a later app sends another version that may mean something else, a hook does nothing
and says so.

## Install

1. Get the files and read the script you want:

   ```sh
   git clone https://github.com/pasrom/meeting-transcriber-hooks
   cd meeting-transcriber-hooks
   less copy-notes/copy-notes.sh
   ```

   `git` comes with Apple's developer tools, which macOS offers to install when you use
   it for the first time. Without it, this fetches one script and a sample to try it
   with:

   ```sh
   mkdir -p meeting-transcriber-hooks && cd meeting-transcriber-hooks
   base=https://raw.githubusercontent.com/pasrom/meeting-transcriber-hooks/main
   curl -f --create-dirs -o copy-notes/copy-notes.sh "$base/copy-notes/copy-notes.sh" \
       -o tests/samples/notes.finished.json "$base/tests/samples/notes.finished.json"
   less copy-notes/copy-notes.sh
   ```

2. Copy it to a place of its own. The app then never runs a file that a `git pull` has
   changed before you have read it. Do not keep the script in Desktop, Documents or
   Downloads: macOS does not let it be read there and does not ask, and the app shows
   exit code 126.

   ```sh
   mkdir -p ~/MeetingHooks
   install -m 755 copy-notes/copy-notes.sh ~/MeetingHooks/
   ```

3. Write its settings, as the README of the hook shows.
4. [Try it](#try-it-without-a-meeting).
5. In the app: **Settings → Integrations → Hooks → Add Hook…**, select the file in
   `MeetingHooks`, and turn on the events its README names. Add each hook once, and do not
   point two hooks at the same folder: in one that macOS protects, such as Documents, a hook
   may not be able to read what another has written, and each file would be there twice.

To update, read what changed and copy the file again. The settings stay.

## Try it without a meeting

This does what the app does: it starts the hook in a folder with copies of the files and
gives it an event. Start it in the folder from step 1, after writing the settings. Every
try gets an `event_id` of its own, so you can repeat it as often as you like.

```sh
sample=$PWD/tests/samples/notes.finished.json
cd "$(mktemp -d)"
mkdir input
echo '# Notes' > input/notes.md
echo 'Speaker A: Hello' > input/transcript.txt
sed "s/\"event_id\":\"[^\"]*\"/\"event_id\":\"test-$(uuidgen)\"/" "$sample" > event.json
~/MeetingHooks/copy-notes.sh < event.json && echo worked
```

The hook then does its work for a meeting called "Weekly planning"; `webhook` really
sends it to the address in its settings. Your terminal can have permissions a hook does
not have, so this does not show whether macOS lets the hook write into a folder it
protects.

## Settings

Each hook reads one file, `~/.config/meeting-transcriber-hooks/<hook>.conf`:

```
# a comment
name = value
```

Everything after the first `=` is the value: no quotes, and no comment behind it. The
file has to be yours and closed to others (`chmod 600`), and a name the hook does not
know is an error.

The hooks look at the owner and the mode only. Access rules of a folder, such as an access
control list or those of a network drive, can still let others read a file with mode 600.
So keep settings and secret files in a local folder of your own without such rules.

Why a file: the app starts a hook without arguments and with a fixed environment, and
the script itself has to stay as it is, so that you can compare and replace it. The
file is read as text and never run.

## How the app starts a built-in hook

This describes what the app and these scripts agree on, for people who read the scripts.
**It is not a promise to anybody else**: it can change with any version, and the app does
not do it for programs you add yourself.

- The environment has `MEETING_TRANSCRIBER_HOOK_SETTINGS_FD=3`, and the settings are on
  descriptor 3, in the form shown above. The file in `~/.config` is then not read, not even
  when nothing arrives: the hook fails.
- The hook reads them before it starts any other program, closes the descriptor and removes
  the variable.
- One more name is needed there: `instance`, a UUID. The hook remembers what it has done in
  `~/.local/state/meeting-transcriber-hooks/<hook>-<instance>/`, apart from a hook you have
  installed yourself. What is remembered belongs to one destination: with another folder or
  address, the app has to give another `instance`.
- `webhook` also takes `secret`, the secret itself, without quotes around it. For none, the
  line is left out: an empty one fails. A file with settings cannot hold it.
- `test = yes` makes it a trial, which is not remembered and waits for no other run.
  `webhook` sends the event it gets once, marked as [its README](webhook/#what-is-sent)
  says. The others write a new file, `Meeting Transcriber test [<date and time>].md`. With
  an event the hook does nothing for, a trial fails.

## When something goes wrong

The app shows failed runs under **Settings → Integrations → Hooks**, with the hook's
message under *Show Details* and *Run Again* to repeat them. The messages hold no
titles, file names or text from a meeting. *Run Again* uses the settings and files as they
are now, so a setting you have changed also applies to older meetings.

The app can send the same event twice, so each hook remembers what it has done, as
small files in `~/.local/state/meeting-transcriber-hooks/<hook>/`, without a title or a
file name in them. Only one run of a hook works at a time, and others wait for it. For a
built-in hook, both are true of each `instance`, and neither of a trial.

**Removing that folder makes the hook forget every meeting, not only the last one.** If
the app then sends an old event again, the hook does its work a second time: `webhook`
sends the meeting again, and the others can make a second file. You do not need it to try
a hook, and never do it while one is running.

A hook can also miss an event, for example when the app crashes. See
[Duplicates and missed events](https://github.com/pasrom/meeting-transcriber/blob/main/docs/hooks.md#duplicates-and-missed-events).

## Planned

Hooks that have the notes written by another program, such as Codex or Gemini
([#654](https://github.com/pasrom/meeting-transcriber/issues/654)). The app lacks two
things for it: an event for a finished transcript, and a way to take notes back from a
hook.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Security problems: [SECURITY.md](SECURITY.md).
Licence: [MIT](LICENSE).
