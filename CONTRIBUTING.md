# Contributing

People add these scripts to an app that hands them the notes of their meetings. So
reviews are strict, and a hook that is small and easy to read has the best chance. Open
an issue before you write a new one.

## What a hook must fulfil

**The contract** is the app's
[`docs/hooks.md`](https://github.com/pasrom/meeting-transcriber/blob/main/docs/hooks.md).
If it does not allow something, do not work around it: open an issue there.

- Read the copies (`input_path`), never `path`.
- Expect null where the contract says "or null". Ignore unknown fields, and do nothing
  for an unknown event.
- A repeated `event_id` does nothing a second time.
- Finish within ten minutes, with exit code 0 only if it worked.

**Safety**

- Titles and file names are text from strangers: quotes, line breaks, slashes, a leading
  dash, `..`, any length. Never run them or use them as an option. One may become part
  of a file name only after `safe_name`, and never a folder.
- Never overwrite a file, and never write through a link.
- `umask 077` before the first file.
- No title, file name or text of a meeting in an error message.
- Secrets come from a file with mode 600, the Keychain or, for a built-in hook, the app.
  They are never in the script, in the file with the settings, in arguments or in a message.
- Nothing downloads or updates itself, and nothing is sent that the README does not
  name.

**Form**

- One folder with one script of the same name and a README: what it does, what it needs,
  how to install it, what leaves the Mac.
- `/bin/sh` and what comes with macOS. Another language needs a reason in the README.
- Settings in `~/.config/meeting-transcriber-hooks/<hook>.conf`, read with the lines all
  hooks share.
- One file, so that people can read all of what they add. The lines between
  `# --- common` and `# --- end of common`, and those of `files`, are therefore the same
  in every hook. Change them everywhere at once; a test compares them.

## Tests

```sh
tests/run.sh              # all of them, a few minutes
tests/run.sh obsidian     # those with "obsidian" in the name
shellcheck -x ./*/*.sh    # brew install shellcheck
```

The tests need macOS and `/usr/bin/python3` from Apple's developer tools, for a web
server on 127.0.0.1. The hooks do not need it. The tests write only into a new temporary
folder, and a hook gets a home folder in there.

- A test is a function called `test_` and small letters, in a file called `test_*.sh`.
  The runner refuses anything else that looks like one.
- Add a new hook to the lists in `tests/test_every_hook.sh` and
  `tests/test_from_the_app.sh`, and to the one in `tests/test_files.sh` if it writes
  files.
- Write the test first. Every test has to fail without the behaviour it covers: take the
  line out and see.
- No real meetings, names or vaults in tests.

## Commits and pull requests

- [Conventional Commits](https://www.conventionalcommits.org/), one change per commit,
  with a body that says why.
- No trailers written by tools, no paths from your machine, no names of real people.
- Say in the pull request what you tried with the real app, and what you did not.

By contributing, you agree that your contributions are licensed under the
[MIT License](LICENSE).
