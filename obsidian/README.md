# obsidian

Puts the notes of every finished meeting into a folder of an
[Obsidian](https://obsidian.md) vault, as `2026-01-15 Weekly planning.md`:

```
---
title: "Weekly planning"
date: 2026-01-15
source: "Meeting Transcriber"
---

(the notes)
```

- **Event:** `notes.finished`
- **Needs:** nothing that macOS does not have. Obsidian does not have to run
- **Leaves the Mac:** nothing by this hook. If you synchronise the vault, the notes go
  where the vault goes

## Install

Copy the script as the [main README](../README.md#install) shows, with `obsidian` for
`copy-notes`, then write the settings, with the folder of your vault for `~/Vault`:

```sh
mkdir -p ~/.config/meeting-transcriber-hooks ~/Vault/Meetings
cat > ~/.config/meeting-transcriber-hooks/obsidian.conf <<'EOF'
folder = ~/Vault/Meetings
EOF
chmod 600 ~/.config/meeting-transcriber-hooks/obsidian.conf
```

| Name | Meaning |
|---|---|
| `folder` | The folder in the vault. Starts with `/` or `~/` and has to exist |

The folder can be in Documents, Desktop or Downloads: macOS lets the hook add new files
there without asking (tried on macOS 27.2). iCloud Drive is not tested, so try it with
one meeting first. The script itself must not be in those folders.

In Documents, Desktop and Downloads the hook cannot read notes that other programs made.
If one of them has the same name, it stays as it is and the new note gets a number.

## Good to know

- `date` is the day the recording began, in the time zone of the Mac. For an import,
  which the app did not record, it is the day the notes were made.
- A meeting without a title is called "Meeting".
- With **Add YAML frontmatter** in the app, its block stays as it is, and the hook adds
  the title and the source to it, and the date if there is none. A key that is there is
  never added again.
- The file name leaves out what Obsidian or a file system cannot take, such as
  `/ : # ^ [ ]`. The title in the front matter keeps it.
- You can edit, rename or move the note: the hook does not touch it again and does not
  write it a second time.
- The files are created with mode 600, readable only for you. Access rules of the folder
  still apply: an access control list or a network drive can let others read them.
- A file that is there is never overwritten. The new one gets a number.
- A file with the same name and the same content counts as already copied. There is no
  second one with a number.
  Two untitled meetings of one day with the same notes therefore give one file.
