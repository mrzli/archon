# Visual Studio Code

Requires Ruby, current VS Code, an interactive terminal, a running Hyprland
session with Lua configuration, `code` and `hyprctl` on `PATH`, and for `start`,
the per-monitor workspaces of Omarchy 4.5 or later.

Start tracks the windows it opens: Hyprland tags each one `archon-vsc`. Only
those windows count as open, and start shows and closes no others. A tracked
window stays tracked while it is open, also after you move it.

## Start

```bash
archon workspaces visual-studio-code start
arc w vsc start
```

With no tracked window open, choose a workspace, then select projects in the terminal checklist. The workspace
number means that workspace of the focused monitor, the one `SUPER` + that number
goes to. The windows open there even when the terminal is on another workspace.
The action is required; `arc w vsc` shows usage and exits with status 2.
Use `arc w vsc --help` for help. The controls are shown in both prompts:

- `j`/`k` or Up/Down moves the cursor.
- Workspace digits `1`–`9` and `0` select a workspace. `0` means workspace 10.
- Space toggles the highlighted project.
- Enter accepts the workspace or project selection.
- Escape cancels the entire selection without opening windows or saving changes.
- Ctrl+C cancels and restores the terminal.

Projects and saved choices work as described in the
[shared project checklist](../README.md); the chosen workspace number is
remembered with them and applies to whichever monitor is focused at the next
start.

Each selected project opens in a new VS Code window, using your existing
settings and extensions. Windows open in checklist order and form one Hyprland
tabbed group on the chosen workspace. The first project is focused when done.
Existing VS Code windows are preserved.

### Start with a group open

When a tracked window is open, start skips the workspace prompt and shows the
project checklist with the projects whose tracked windows are open pre-checked,
not the remembered selection. On Enter, newly checked projects open in new
windows, added as the last tabs of the open group wherever it now is, and
unchecked ones have their windows closed. The first added window is focused.

Before closing anything, start lists the projects it will close and asks
`[y/N]`. Answering anything else closes and opens nothing. Opening alone needs
no confirmation. Escape or Ctrl+C in the checklist cancels. Windows close
through normal close requests, so VS Code can still ask about unsaved files.
Start waits up to 30 seconds and reports the windows still open, then exits with
status 1. The resulting projects are saved, so the next start pre-checks them.
The remembered workspace number is left as it is.

A tracked window whose project folder no longer exists is listed pre-checked
and marked `(missing)`. Unchecking it closes it, with the same confirmation.

A new group opens only when no tracked window is open.

While assembling the group, windows briefly appear on a temporary named
workspace. If opening or grouping fails, windows already opened are moved to
the chosen workspace, or stay with the open group, and the failure is reported. If moving a window through
Omarchy's workspace helper fails, it can stay on the temporary workspace, and
that failure is reported too. Group locks or window rules that prevent grouping
must be resolved before retrying.

## Stop

```bash
archon workspaces visual-studio-code stop
arc w vsc stop
```

Closes **all VS Code windows in the current Hyprland session**, including windows
opened outside this command. It uses normal window-close requests so VS Code
can save its state and shut down its helper processes. It waits up to 30 seconds
for the windows to close and succeeds when no matching windows are open.

VS Code's configured shutdown confirmations are respected. If windows remain
open, the command reports a failure instead of forcefully terminating them.
Saved selections are preserved, and closed windows are no longer tracked. Stop
also requires Hyprland and `hyprctl`.
