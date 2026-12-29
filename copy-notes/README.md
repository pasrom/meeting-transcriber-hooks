# copy-notes

Copies the notes of every finished meeting into a folder of your choice, and the
transcript too if you want.

- **Event:** `notes.finished`
- **Needs:** nothing that macOS does not have
- **Leaves the Mac:** nothing

## Install

Copy the script as the [main README](../README.md#install) shows, then write the
settings:

```sh
mkdir -p ~/.config/meeting-transcriber-hooks ~/Notes/Meetings
cat > ~/.config/meeting-transcriber-hooks/copy-notes.conf <<'EOF'
folder = ~/Notes/Meetings
transcript = no
EOF
chmod 600 ~/.config/meeting-transcriber-hooks/copy-notes.conf
```

| Name | Meaning |
|---|---|
| `folder` | Where the files go. Starts with `/` or `~/` and has to exist |
| `transcript` | `yes` copies the transcript as well. `no` if left out |

The folder can be in Documents, Desktop or Downloads: macOS lets the hook add new files
there without asking (tried on macOS 27.2). iCloud Drive is not tested, so try it with
one meeting first. The script itself must not be in those folders.

## Good to know

- The files keep the name the app gave the notes, without characters that make
  trouble elsewhere.
- The files are created with mode 600, readable only for you. Access rules of the folder
  still apply: an access control list or a network drive can let others read them.
- A file that is there is never overwritten. The new one gets a number:
  `name 2.md`. Notes and transcript get the same number, so that they stay together.
- A file that is already there with the same content, under the name and number both files
  are to have, is not copied again. If either of the two needs another number, both are
  copied under that one, also the one that has not changed.
- The app puts the full transcript into the notes unless **Include full transcript** is
  off under **Settings → Meeting Notes**. `transcript` is about the separate file.
- If the app keeps no transcript, only the notes are copied. If `transcript` is `yes` and
  the app keeps one but made no copy for the hook, the run fails after the notes are
  copied.
- Turning `transcript` on later does not fetch older transcripts.
