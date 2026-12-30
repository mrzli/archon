# Herdr workspaces command

```bash
archon workspaces herdr start
archon workspaces herdr start --ai codex
archon workspaces herdr stop
archon workspaces herdr restart
archon workspaces herdr restart --ai codex
archon workspaces herdr kill
archon workspaces herdr --help
```

Start makes the open workspaces match a [shared project checklist](../README.md)
and gives each newly checked project a workspace labelled with the project
folder name, with the default tabs and the `--ai` tool. Same-named projects get
separate workspaces. Workspace IDs are remembered in
`${XDG_STATE_HOME:-~/.local/state}/archon/workspaces/herdr.json`; keep this file
so later starts reuse the same workspaces. A workspace you renamed gets its
folder name back.

While the `archon` session has Archon workspaces, the checklist pre-checks the
projects that have a workspace now. Otherwise it pre-checks the remembered
selection.
On Enter, start launches the session when needed, opens newly checked
projects, and closes unchecked ones. Workspaces that Archon did not create are
not shown and are never closed. Escape or Ctrl+C in the checklist cancels.

Before closing anything, start lists the projects it will close and asks
`[y/N]`. Answering anything else closes and opens nothing. Opening alone needs
no confirmation. When start launches a session that restores saved workspaces,
the unchecked ones among them are closed after the same confirmation, and
declining it stops the session again. The checked projects are saved before
anything opens, so restart brings back the same set and retries a project that
failed to open. A project whose workspace fails to close stays saved.

An open workspace whose project folder no longer exists is listed pre-checked
and marked `(missing)`. Unchecking it closes it, with the same confirmation.
Leaving it checked keeps it open as it is, and it stays in the saved projects
while it is open. Start never creates a workspace for a missing folder. A
workspace you renamed is not listed once its folder is gone, because Archon can
no longer tell it from one it did not create.

Repeated starts preserve existing workspaces and relaunch the AI tool in its
single-pane tab when only a bash prompt is running there.
Running programs and native agent restores are left alone. Failed creations roll
back their new resources, and later projects are still attempted. A project
that fails is reported, start continues with the others, and exits with
status 1. When start runs inside a workspace that it closes, it saves the
result first and closes that workspace last, which also ends start.

Interactive starts outside Herdr attach in the current terminal and focus the
first selected project. Inside Herdr, the current view is preserved.

Everything runs in the dedicated Herdr session `archon`; start launches its
server when needed, first waiting up to 10 seconds for a session that is still
shutting down. Its panes never show the prompt's SSH hostname badge when start
launched the server, also when you view them over SSH. Other Herdr sessions are
unaffected.

## Stop

Stop shuts down the entire `archon` session, including workspaces you added
there, and keeps its saved layout. Stopping a stopped session succeeds. From a
Herdr pane it runs independently, so closing that pane does not interrupt it.

## Restart

Restart stops the `archon` session, waits until it has exited, then starts the
remembered project selection without showing the checklist. Saved layouts are
kept, as with stop and start. Outside Herdr it attaches afterwards. From a Herdr
pane it runs independently: your Herdr view closes, and a terminal attached by
`arc w h start` reattaches once the restart finishes. Otherwise, reattach with
`herdr --session archon`. With no remembered projects, it only stops the
session.

Logs are saved under `${XDG_STATE_HOME:-~/.local/state}/archon/`:
`workspaces-herdr-server.log` for the server and `workspaces-herdr-stop.log`
for stop, restart and kill.

## Kill

Stops **all Herdr sessions**, including sessions outside Archon, and clears
saved layouts for running and stopped sessions. The next start creates fresh
workspaces for the selected projects. Project files, shared Herdr
configuration, and the project checklist are preserved. Later sessions are
still attempted if one fails, and repeated kills succeed.
