# Shell Tab completion

Status: agreed and built on the `shell-completion` branch, not yet merged.

Source: the user's request, and the trading-app handoff for `bin/dev`
completion.

## Agreed

- One generic completion function in `data/home/.config/archon/bashrc`,
  registered for `dev`, `arc`, and `archon`. It knows no program's commands.
- The contract, written down beside the function:
  - `<program> __complete <word>…` gets the words after the program, up to and
    including the word under the cursor, which may be empty.
  - The first output line is `words` or `files`. After `words`, each line is
    one whole choice that starts with the word under the cursor, such as
    `--kind=code` for `--kind=co`. `files` asks for file name completion.
  - A nonzero exit or no output completes nothing.
  - The function keeps a word such as `--kind=co` whole and adds no space after
    a choice ending in `=`.
  - The hidden command does not appear in help.
- For `dev`, the function runs only when the command word ends in `bin/dev`,
  names an executable file, and that file's first 1024 bytes contain
  `archon-completion: __complete`, usually as a comment near the top (the
  argcomplete marker idiom). Otherwise it falls back to file name completion
  and never runs the file.
- `arc` and `archon` implement `__complete` themselves, answering from their own
  commands. Each repository's `bin/dev` implements it in its own repository.
- `arc` describes each command's subcommands, short forms, options, and values
  once, in data. A shared unit inside the CLI reads that description for
  routing, option validation, help, and `__complete`. Today each command
  routes, validates, and writes help by hand. The commands' work is unchanged.
- `arc` starts in about 0.1 seconds, which is acceptable per Tab.
- Git alias completion: one generic function in the managed bashrc replaces the
  alias with its text and hands the line to git's completion through
  bash-completion's public `_comp_command_offset` (since 2.12; the machine has
  2.18). At load it registers itself for every alias whose text is plain
  `git` words. Aliases with shell syntax, such as `$(…)` or `&&`, and
  functions are skipped. A code comment names the relied-on helper, and a test
  runs the real completion in a non-interactive shell. An experiment confirmed
  `gco` (branches) and `gstp` (stash entries).

## Rejected options

- A hand-written bash completion script for `arc`: a second command list that
  drifts.
- A completion description beside today's routing and help: also a second list.
- Reading commands from help text: breaks on wording changes.
- `__git_complete` per alias: a hand-kept list, and it cannot complete aliases
  with a fixed extra word, such as `gstp` (`git stash pop`).

## Order

1. The bashrc: the generic completion function, the contract in
   `docs/shell-completion.md` with a pointer comment in the bashrc, and git
   alias completion. Afterwards, a handoff to trading-app that the contract is
   live.
2. `arc`: the shared unit that reads command descriptions, then each command
   moved onto it in its own commit, then `__complete`. Merged only once every
   command has moved.
