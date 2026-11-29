# Workspace start that adds and closes projects

Status: agreed and built on the `workspace-edit` branch. The real-window VS
Code check is still to run before merging.

## Problem

Herdr and tmux workspaces could gain projects by running `start` again, but no
command closed a project's workspace. Unchecking a project in `start` only
dropped it from the saved selection. VS Code `start` opened a whole new window
group each time.

## Decision

`start` makes what is open match the checklist, on every backend. There is no
separate `edit` action.

- Checklist: when Archon workspaces are open, it pre-checks the projects that
  are actually open. Otherwise, including a running server with none of
  Archon's workspaces, it pre-checks the saved selection.
- Open managed workspaces whose project folder is gone are listed pre-checked
  as "(missing)". Unchecking one closes it. They are never created or
  reopened.
- On Enter, it launches the Herdr session or tmux server when needed, opens
  newly checked projects with the default tabs (shell and AI tool, `--ai`
  applies to new ones), and closes unchecked open ones.
- Before closing anything, it lists the projects it will close and asks for
  confirmation. Only `y` or `yes` accepts. Declining closes nothing and opens
  nothing. Opening alone needs no confirmation.
- After confirmation and before opening anything, it saves the accepted
  selection (checked projects minus confirmed closes), so `restart` retries a
  project whose open failed. A project whose close fails stays saved. Missing
  projects stay saved only while open.
- When the Herdr session was not running, Herdr restores its saved workspaces
  on launch, and unchecked restored ones are confirmed for closing after the
  launch. Declining then restores the previous selection and stops the
  session this start launched, so nothing changes.
- With nothing checked, it opens nothing and does not attach.
- Outside Herdr or tmux it attaches afterwards, as before. Inside, the current
  view is preserved. When it runs inside a workspace it closes, that one closes
  last, after saving.
- A project that fails to open is reported and skipped, and the rest proceed.
- Workspaces Archon does not manage are neither shown nor closed.
- `stop`, `restart`, and `kill` are unchanged. `restart` uses the saved
  selection without a checklist.

"Open" means, per backend:

- Herdr: a workspace ID remembered in `herdr.json` that the `archon` session
  still lists. For a project whose folder is gone, only while the workspace
  keeps the folder's name as its label.
- tmux: a session marked `@archon-managed`, with its project from
  `@archon-project`.

Closing uses Herdr `workspace close` and tmux `kill-session` on the exact
session name.

## Visual Studio Code

`start` works on the window group it opened.

- When a tracked window is open, it skips the workspace prompt, pre-checks the
  open projects, appends newly checked ones as tabs at the end of the open
  group wherever it now is, and closes unchecked ones.
- When no tracked window is open, it asks for the workspace and opens a new
  group, as before.
- Closing confirms first, then sends normal close requests, so VS Code can
  still ask about unsaved files. Windows still open after 30 seconds are
  reported, as `stop` does.
- Window tracking: each opened project window's Hyprland address is saved per
  project in `visual-studio-code.json`, and the window is tagged `archon-vsc`.
  A saved address counts as open only while that window exists and carries the
  tag. The tag dies with the window, so a new window that reuses an address,
  or any window after a new login, is ignored. Windows opened outside Archon
  are never shown or closed.

The Hyprland wiki documents window tags on its window rules page. Adding a
window to an existing group still needs the real-window check before merging.

## Rejected options

- Separate `add` and `remove` actions: each shows only half the state, and a
  swap takes two commands.
- A separate `edit` action beside `start`: both could add projects to a running
  set, so two commands did one job. With a close confirmation, `start` can
  close safely, and nothing runs `start` unattended.
- Making `start` fail while workspaces run: loses reattaching and retrying, and
  breaks the workspaces rule that starting something running must succeed.
- Identifying VS Code windows by title: breaks with a custom `window.title`
  setting and cannot tell same-named projects apart.
- Addresses alone: Hyprland can reuse a closed window's address.
- Hyprland's `stableId`: the API stubs list it without saying what it promises.
- Keeping VS Code `start` opening a new group each time: it duplicates windows.

## Verification

- Default suite with fake backends: pre-checked state when running and not,
  open, close, decline, missing, failed open, saved selection, repeat safety,
  attach behavior.
- `bash components/archon-cli/tests/run-integration.sh` with real Herdr and
  tmux: closing a workspace leaves the others and unmanaged ones untouched,
  including from inside a closed session.
- The real-window VS Code check before merging.
