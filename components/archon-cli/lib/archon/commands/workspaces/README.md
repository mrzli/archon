# Workspaces command

List available projects or choose a backend explicitly. There is no default backend.
`w` aliases `workspaces`, `h` aliases `herdr`, and `t` aliases `tmux`.

Every direct directory under `~/projects/cloned` is a project.
`~/projects/personal` is a project itself, and so is each owner or
organization directory under it and each directory directly under an owner.
The `personal` project lets one workspace work across all owners, and an owner
project across that owner's repositories. Discovery does not search deeper,
require Git, or follow directory symlinks. It lists a hidden directory, whose
name starts with `.`, only when it is a Git repository, such as the dot
repository `mrzli-jslib/.meta`. Projects are sorted alphabetically, `personal`
directly above its owners and each owner followed by its projects. All backends
share this discovery and project checklist.

Terminal backend start requires an interactive terminal. Use `j`/`k` or Up/Down
to move, Space to toggle projects, and Enter to accept. Escape or Ctrl+C cancels
without saving.
There is no desktop workspace prompt for terminal backends.

Selections are remembered independently under
`${XDG_STATE_HOME:-~/.local/state}/archon/workspaces/`:

- `herdr.json`: Herdr project selection.
- `tmux.json`: tmux project selection.
- `visual-studio-code.json`: VS Code workspace and project selection, and the
  windows that start opened.

Each backend starts with no projects selected when its file does not exist.
Removed projects are omitted and new ones start unchecked. An accepted empty
selection is saved and opens nothing. While workspaces are running, start
pre-checks the projects that are open instead of the remembered selection, and
unchecking an open project closes it after a confirmation. See each backend's
usage for details.

Each terminal project has tabs for a shell and an AI tool.
`--ai claude` is the default and runs `claude --continue`, or `claude` when the
project has no saved conversation; `--ai codex` runs `codex resume --last`. The
tool must be on `PATH`, and the option applies to newly created workspaces,
including those that start opens into a running session.
Development servers are not started.

## Herdr

Requires Herdr and the selected AI tool on `PATH`.

```bash
arc w h start
arc w h start --ai codex
arc w h stop
arc w h restart
arc w h kill
arc w h --help
```

See [Herdr usage](./herdr/README.md).

## List

List discovered paths in checklist order without starting a backend:

```bash
archon workspaces list
arc w list
```

Missing roots are treated as empty. Listing takes no options except help.

## tmux

Requires tmux and the selected AI tool on `PATH`.

```bash
arc w t start
arc w t start --ai codex
arc w t stop
arc w t restart
arc w t kill
arc w t --help
```

See [tmux usage](./tmux/README.md).

## Visual Studio Code

Requires an interactive terminal, Hyprland, `hyprctl`, and `code` on `PATH`.
`vsc` aliases `visual-studio-code` within `workspaces`.

```bash
archon workspaces visual-studio-code start
arc w vsc start
arc w vsc stop
arc w vsc --help
```

Start chooses a workspace of the focused monitor, then projects in the shared
checklist, and opens them as one tabbed group. While a group is open, start skips
the workspace choice and changes which projects have a window in it instead. Stop closes all VS
Code windows in the current Hyprland session. See
[Visual Studio Code usage](./visual_studio_code/README.md).
