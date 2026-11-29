# Herdr workspaces command

```bash
archon workspaces herdr edit
archon workspaces herdr edit --ai codex
archon workspaces herdr start
archon workspaces herdr start --ai codex
archon workspaces herdr stop
archon workspaces herdr restart
archon workspaces herdr restart --ai codex
archon workspaces herdr kill
archon workspaces herdr --help
```

Start chooses projects using the [shared project checklist](../README.md) and
gives each one a workspace labelled with the project folder name. Same-named
projects get separate workspaces. Workspace IDs are remembered in
`${XDG_STATE_HOME:-~/.local/state}/archon/workspaces/herdr.json`; keep this file
so later starts reuse the same workspaces. A workspace you renamed gets its
folder name back.

Repeated starts preserve existing workspaces and relaunch the AI tool in its
single-pane tab when only a bash prompt is running there.
Running programs and native agent restores are left alone. Failed creations roll
back their new resources, and later projects are still attempted.

Interactive starts outside Herdr attach in the current terminal and focus the
first selected project. Inside Herdr, the current view is preserved.

Everything runs in the dedicated Herdr session `archon`; start launches its
server when needed, first waiting up to 10 seconds for a session that is still
shutting down. Other Herdr sessions are unaffected.

## Edit

Edit changes which projects have an open workspace without attaching or
changing your view. It shows the [shared project checklist](../README.md) with
the projects that currently have a workspace pre-checked, not the saved
selection. On Enter, newly checked projects get workspaces with the default
tabs and `--ai` tool, and unchecked ones have their workspaces closed.

Before closing anything, edit lists the projects it will close and asks
`[y/N]`. Answering anything else closes and opens nothing. Opening alone needs
no confirmation. Escape or Ctrl+C in the checklist cancels. The resulting
projects are saved, so restart brings back the same set. Workspaces that Archon
did not create are not shown and are never closed.

An open workspace whose project folder no longer exists is listed pre-checked
and marked `(missing)`. Unchecking it closes it, with the same confirmation.
Leaving it checked keeps it open as it is, and it stays in the saved projects
while it is open. Edit never creates a workspace for a missing folder. A
workspace you renamed is not listed once its folder is gone, because Archon can
no longer tell it from one it did not create.

When the `archon` session is not running, edit changes nothing, says so, and
exits with status 1. Use start to launch it. If a project fails, edit reports
it, continues with the others, and exits with status 1.
When edit runs inside a workspace that it closes, it saves the result first and
closes that workspace last, which also ends edit.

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
