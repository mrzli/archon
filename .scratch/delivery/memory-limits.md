# Memory limits for VS Code and Claude sessions

Queue for the three changes the user agreed to on 2026-12-29, from a handoff by
a session in the `nereus` project. About 2,200 `rg` processes, very likely
started by the VS Code extension Auto Import, used up the laptop's memory. This
ended the terminal with every Claude session in it.

## 1. Remove the extension Auto Import

- Decision: remove `steoates.autoimport` from `data/vscode-extensions.txt`. Add
  `migrations/uninstall-auto-import.sh`, modeled on
  `migrations/uninstall-todo-tree.sh`, which uninstalls it. VS Code adds imports
  for TypeScript and JavaScript by itself.
- Model: a fork of the main session, since the change is small.
- Footprint: `data/vscode-extensions.txt`, `migrations/`.
- Depends on: nothing.
- Status: in progress.
- Started: 2026-12-29 08:06.

## 2. Hide agents' worktrees from VS Code

- Decision: in `data/home/.config/Code/User/settings.json`, exclude
  `**/.claude/worktrees` in `files.exclude`, `files.watcherExclude`, and
  `search.exclude`. The user accepts that the folder disappears from the file
  list. Check in primary sources whether the installed extensions whose language
  servers look for files by themselves, such as Tailwind CSS and Angular, need
  a setting of their own. Add a documented one where needed, keeping its
  default values.
- Model: a fork of the main session, since the change is small.
- Footprint: `data/home/.config/Code/User/settings.json`.
- Depends on: nothing.
- Status: in progress.
- Started: 2026-12-29 08:06.

## 3. A memory limit of 24 GB for each Claude Code session

- Decision: the limit is agreed, its design is not. The design is being worked
  out in the main session. Not ready.
- Status: blocked until the user agrees to the design in
  `.scratch/design/claude-session-memory-limit.md`.
