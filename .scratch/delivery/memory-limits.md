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

- Decision: as in `docs/claude-session-limits.md`, which the
  user agreed to on 2026-12-29. The processor must only be slowed down, never
  cause anything to be ended. Codex is left for later (backlog 12).
- Model: Sonnet. It spans several units, and the design settles its questions.
- Footprint: `data/home/.local/bin/claude`,
  `data/home/.config/systemd/user/app-claude.slice`,
  `components/archon-cli/lib/archon/commands/agents/claude.rb` and its tests,
  `setup/setup.rb` and its tests, `tests/`, `docs/`, and backlog 11.
- Depends on: nothing that is not integrated.
- Status: integrated.
- Commits: 401e972 to 52afb1d.
- Times: started 2026-12-29 08:17, integrated 2026-12-29 08:35, 18 min. The
  implementer ran 374, 284, and 195 s.
- Measurements: implementer Sonnet, 205,958 tokens at its last report, no
  restarts. Its reviews by Opus 5.6 found 1 major, 4 minor, and 4 nits in
  total. The major finding was that sessions left Omarchy's memory cap. Its
  first fix, planned in the main session, weakened the processor priority
  against browsers, so the middle-tier implementer replaced it, and the review
  of that fix found nothing. Its first run of the required checks passed.

## 4. A command that runs waiting migrations: `arc migrate`

- Decision, agreed by the user on 2026-12-29:
  - `arc migrate` runs each migration in `migrations/` that this machine has not
    run yet, in the order of the file names. It records each one as soon as it
    succeeds. When one fails, it stops, names it, and exits with an error. The
    next `arc migrate` starts again with that one.
  - `arc migrate status` lists the waiting migrations and the finished ones with
    the time they ran. It runs nothing.
  - The file name identifies a migration. Names start with the date the
    migration was added, such as `2026-12-29-uninstall-auto-import.sh`, which
    also sets the order. A file whose name has no date is an error that names
    the file. Rename the two existing migrations, with the date Git shows each
    was added.
  - Each machine keeps its record in
    `${XDG_STATE_HOME:-~/.local/state}/archon/migrations.json`, a list of
    entries with the name and the time. The user deletes a migration's file once
    it has run on all machines. Its record stays and does no harm, and `status`
    leaves it out. A missing `migrations/` folder means that nothing waits,
    since Git does not keep an empty folder.
  - Setup never runs a migration. At its end, it says how many are waiting and
    to run `arc migrate`, and says nothing when none are. The logic that finds
    them exists once.
  - `AGENTS.md` gets the rules: the dated name, that a migration must be safe to
    run twice and on a machine that never had the old state, and that the user
    runs them with `arc migrate`. Its removal rule stays as it is.
- Model: Sonnet. It spans several units, and the decision leaves no design
  question open.
- Footprint: a new command in `components/archon-cli/`, its tests and README,
  `migrations/`, `setup/setup.rb` and its tests, `AGENTS.md`, and `docs/`.
- Depends on: the setup change of item 3. It starts from 44e117b, on the
  branch of item 3, whose remaining work does not touch the same files.
- Status: integrated.
- Commits: 8421071 to 309e9cd.
- Times: started 2026-12-29 08:30, integrated 2026-12-29 08:43, 13 min. The
  implementer ran 709 s.
- Measurements: implementer Sonnet, 172,216 tokens, no restarts. Its reviews by
  Opus 5.6 found 3 minor findings and 4 nits, with one fix round and one nit
  applied as suggested. One minor finding stays open: a dated file without the
  `.sh` ending is skipped without a message. Its first run of the required
  checks passed.
