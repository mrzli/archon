# Shell completion

The managed bashrc (`data/home/.config/archon/bashrc`) completes the programs
`dev`, `arc`, and `archon` on Tab. It knows none of their commands. It asks the
program, so each program owns its completions.

## Which program is asked

- `arc` and `archon`: the command as typed, with a leading `~` expanded.
- `dev`: only when the command word is `bin/dev` or ends in `/bin/dev`, names
  an executable file, such as `./bin/dev` or `~/x/bin/dev`, and that file
  declares support. Any other `dev` gets file name completion and is never
  run.

A `bin/dev` declares support with a line containing
`archon-completion: __complete` within its first 1024 bytes, usually a comment
near the top:

```bash
#!/usr/bin/env bash
# archon-completion: __complete
```

Without that line, the file is never run on Tab, so a `bin/dev` that does not
implement `__complete`, such as one that starts a server, is unaffected.

## The `__complete` command

The program implements a hidden command:

```
<program> __complete <word>...
```

The words are the words after the program, up to the cursor. The last word is
the part of the word under the cursor that comes before the cursor:
`./bin/dev ru|n` runs `__complete ru`. It is empty when the cursor follows a
space: `./bin/dev run |` runs `__complete run ""`. A word such as `--kind=co` is
passed whole, not split at `=`.

The first line of output is one of:

- `words`: each following line is one whole choice. Every choice starts with
  the last word, so `--kind=co` gets `--kind=code`, not `code`.
- `files`: bash completes file names.

A nonzero exit, or no output, completes nothing. The function discards
standard error. A program that does not implement `__complete` therefore
completes nothing.

The function hands bash only the part of each choice after the last `=` or
`:` of the word, because bash replaces only that part of the word.

After a single choice that ends in `=`, bash adds no space, so the user can
type the value. Any other choice is followed by a space.

The command stays out of the program's help.

## Git aliases

For every alias defined when the managed bashrc loads whose text is `git` followed by plain
words, such as `gco` (`git checkout`) or `gstp` (`git stash pop`), Tab runs
git's completion on the expanded line. Aliases with shell syntax, such as
`gpsup` or `gfagl`, and functions are not completed.
