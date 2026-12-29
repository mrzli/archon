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
- Status: integrated.
- Commits: 4004c61.
- Times: started 2026-12-29 08:06, integrated 2026-12-29 08:14, 8 min. The
  implementer ran 87 s.
- Measurements: implementer Opus 5.6 (fork), 82554 tokens, no restarts. The
  review found nothing, so there were no fix rounds. The implementer's first run
  of the required checks passed. After the rebase, the full checks failed twice in
  background runs and passed in the foreground. The test that failed,
  "Ctrl+C during a projects command", also fails on `master` when the caller
  ignores Ctrl+C. Why it failed in the background is not known.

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
- Status: integrated.
- Commits: e0d2122.
- Times: started 2026-12-29 08:06, integrated 2026-12-29 08:14, 8 min. The
  implementer ran 66 s.
- Measurements: implementer Opus 5.6 (fork), 115691 tokens, no restarts. The
  review found nothing, so there were no fix rounds. The implementer's first run
  of the required checks passed.

## 3. A memory limit and a processor priority for each Claude Code session

- Decision: as in `.scratch/design/claude-session-memory-limit.md`, which the
  user agreed to on 2026-12-29. The processor must only be slowed down, never
  cause anything to be ended. Codex is left for later (backlog 12).
- Model: Sonnet. It spans several units, and the design settles its questions.
- Footprint: `data/home/.local/bin/claude`,
  `data/home/.config/systemd/user/app-claude.slice`,
  `components/archon-cli/lib/archon/commands/agents/claude.rb` and its tests,
  `tests/`, `docs/`, and backlog 11.
- Depends on: nothing that is not integrated.
- Status: in progress.
- Started: 2026-12-29 08:17.
