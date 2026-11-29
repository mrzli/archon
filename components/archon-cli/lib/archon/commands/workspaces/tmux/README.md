# tmux workspaces command

```bash
archon workspaces tmux start
archon workspaces tmux start --ai codex
archon workspaces tmux stop
archon workspaces tmux restart
archon workspaces tmux restart --ai codex
archon workspaces tmux kill
archon workspaces tmux --help
```

Start makes the open sessions match a [shared project checklist](../README.md)
and gives each newly checked project a session named after the project folder,
with `.` and `:` replaced by `-`, with the default tabs and the `--ai` tool.
tmux requires unique names, so start reports projects whose names conflict and
refuses to reuse another project's session.

While a tmux server has Archon sessions, the checklist pre-checks the projects
that have a session now. Otherwise it pre-checks the remembered selection. On
Enter, start opens newly checked projects, starting the server when needed, and
closes unchecked ones. Sessions that Archon did not create are not shown and
are never closed. Escape or Ctrl+C in the checklist cancels.

Before closing anything, start lists the projects it will close and asks
`[y/N]`. Answering anything else closes and opens nothing. Opening alone needs
no confirmation. The checked projects are saved before anything opens, so
restart brings back the same set and retries a project that failed to open. A
project whose session fails to close stays saved.

An open session whose project folder no longer exists is listed pre-checked
and marked `(missing)`. Unchecking it closes it, with the same confirmation.
Leaving it checked keeps it open as it is, and it stays in the saved projects
while it is open. Start never creates a session for a missing folder.

Repeated starts preserve existing sessions. Failed creations roll back their
new resources, and later projects are still attempted. A project that fails is
reported, start continues with the others, and exits with status 1. Newly
checked projects whose session names conflict with each other are reported
before anything changes. When start runs inside a session that it closes, it
saves the result first and closes that session last, which also ends start.

Interactive starts outside tmux attach in the current terminal and focus the
first selected project. Inside tmux, the current view is preserved.

## Stop

Stop closes every Archon-managed session on the current tmux server, including
projects no longer selected or present on disk. Other sessions are preserved,
even when their names look like Archon's. Stopping an absent server succeeds.
From a tmux pane it runs independently, so closing that pane does not interrupt
it. Its log is `${XDG_STATE_HOME:-~/.local/state}/archon/workspaces-tmux-stop.log`.

## Restart

Restart stops Archon-managed sessions like stop, then starts the remembered
project selection without showing the checklist. If closing the last session
left the tmux server shutting down, it waits up to 10 seconds for it to exit.
Outside tmux it attaches afterwards. From a tmux pane it runs independently
and uses the stop log: your view closes, and a terminal attached by
`arc w t start` reattaches once the restart finishes. Otherwise, reattach with
`tmux attach`. With no remembered projects, it only stops the sessions.

## Kill

Stops the **entire current tmux server**, including sessions opened outside
Archon. Other tmux servers are unaffected, and killing a stopped server
succeeds. From a tmux pane it runs independently and uses the stop log.
