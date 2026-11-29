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

## Visual Studio Code

`arc w vsc edit` works on the window group that `start` opens.

- The checklist pre-checks projects whose windows are open in the group. There
  is no workspace prompt.
- Newly checked projects open in new windows, appended as tabs to the existing
  group wherever it now is.
- Closing confirms first, as above, then sends normal close requests, so VS
  Code can still ask about unsaved files. Windows still open after 30 seconds
  are reported, as `stop` does.
- When no tracked window is open, it changes nothing and points to `start`.
- Window tracking: when `start` or `edit` opens a project window, it saves the
  window's Hyprland address per project in `visual-studio-code.json` and tags
  the window `archon-vsc`. A saved address counts as open only while that
  window exists and carries the tag. The tag dies with the window, so a new
  window that reuses an address, or any window after a new login, is ignored.
  Windows opened outside Archon are never shown or closed.

`start` becomes repeat-safe like the terminal backends: projects whose tracked
windows are open are skipped, and missing ones are appended to the existing
group. It opens a new group only when no tracked window is open.

To check before building: the Hyprland wiki documents window tags (the
`window.tag` dispatcher and the `tags` window field listed in
`/usr/share/hypr/stubs/hl.meta.lua`), and adding a window to an existing group
works with the same group commands `start` uses. Test the second on real
windows before relying on it.

## Rejected options

- Separate `add` and `remove` actions: each shows only half the state, and a
  swap takes two commands. Their only advantage, naming projects on the command
  line, could be added to `edit` later.
- Letting `edit` launch a stopped session: it would duplicate `start`.
- Identifying VS Code windows by title: breaks with a custom `window.title`
  setting and cannot tell same-named projects apart.
- Addresses alone: Hyprland can reuse a closed window's address.
- Hyprland's `stableId`: the API stubs list it without saying what it promises.
- Keeping VS Code `start` opening a new group each time: it duplicates windows,
  against the workspaces rule that starting must not duplicate.
- Making `start` close unchecked projects: `start` also launches the session and
  attaches, so every start could kill running work, and it changes existing
  behavior.

## Verification

- Default suite with fake backends: pre-checked state, open, close, decline,
  not running,
  empty result, saved selection, repeat safety.
- `bash components/archon-cli/tests/run-integration.sh` with real Herdr and
  tmux: closing a workspace leaves the others and unmanaged ones untouched.
