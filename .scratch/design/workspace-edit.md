# Workspace edit command

Status: under discussion. Decisions below are agreed unless marked open.

## Problem

Herdr and tmux workspaces can gain projects by running `start` again, but no
command closes a project's workspace. Unchecking a project in `start` only
drops it from the saved selection. VS Code `start` opens a whole new window
group each time.

## Decision

Add an `edit` action to the Herdr and tmux backends:

```bash
arc w h edit
arc w t edit --ai codex
```

- It shows the shared project checklist, with the projects that are actually
  open pre-checked, not the saved selection.
- On Enter, it opens newly checked projects with the default tabs (shell and
  AI tool, `--ai` as for `start`) and closes unchecked open ones.
- Before closing anything, it lists the projects it will close and asks for
  confirmation. Declining closes nothing and opens nothing. Opening alone needs
  no confirmation.
- It saves the resulting selection, so `restart` brings back the same set.
- It never attaches or changes the current view.
- Workspaces Archon does not manage are neither shown nor closed.
- When the Herdr session or tmux server is not running, it changes nothing,
  reports that nothing is running, points to `start`, and exits with status 1.
  Launching stays with `start`, the command that attaches.

"Open" means, per backend:

- Herdr: a workspace ID remembered in `herdr.json` that the `archon` session
  still lists.
- tmux: a session marked `@archon-managed`, with its project from
  `@archon-project`.

Closing uses the operations the backends already use for rollback: Herdr
`workspace close` and tmux `kill-session` on the exact session name.

## Rejected options

- Separate `add` and `remove` actions: each shows only half the state, and a
  swap takes two commands. Their only advantage, naming projects on the command
  line, could be added to `edit` later.
- Letting `edit` launch a stopped session: it would duplicate `start`.
- Making `start` close unchecked projects: `start` also launches the session and
  attaches, so every start could kill running work, and it changes existing
  behavior.

## Open questions

- VS Code: `edit` would need to add a window to the existing tabbed group and
  find a project's window to close, probably by remembering window addresses
  at launch. Planned as a second slice after Herdr and tmux.

## Verification

- Default suite with fake backends: pre-checked state, open, close, decline,
  not running,
  empty result, saved selection, repeat safety.
- `bash components/archon-cli/tests/run-integration.sh` with real Herdr and
  tmux: closing a workspace leaves the others and unmanaged ones untouched.
