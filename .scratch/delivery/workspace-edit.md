# Workspace edit delivery queue

Design: [workspace-edit.md](../design/workspace-edit.md). User branch:
`workspace-edit`.

## 1. `edit` for Herdr and tmux

- Decision: implement the "Decision" section of the design for the Herdr and
  tmux backends: `arc w h edit` and `arc w t edit [--ai claude|codex]`.
  Checklist pre-checks projects actually open (Herdr: remembered workspace IDs
  the `archon` session still lists; tmux: `@archon-managed` sessions by
  `@archon-project`). Enter opens newly checked projects with the default
  tabs and closes unchecked open ones; a close needs a confirmation listing the
  projects, and declining changes nothing. Saves the resulting selection.
  Never attaches or changes the view. Unmanaged workspaces are neither shown
  nor closed. When the session or server is not running, changes nothing,
  says so, points to `start`, exits 1. Update help and READMEs.
- Model: Sonnet, a feature across several units with no open design question.
- Footprint: `components/archon-cli/lib/archon/commands/workspaces/`
  (`shared.rb`, `help.rb`, `project_picker.rb`, `herdr/`, `tmux/`, READMEs),
  `components/archon-cli/tests/` (herdr, tmux, workspaces, terminal,
  integration tests).
- Depends on: none.
- Status: agreed.

## 2. VS Code `edit` and repeat-safe `start`

- Decision: implement the "Visual Studio Code" section of the design: window
  tracking by saved Hyprland address plus the `archon-vsc` window tag,
  `arc w vsc edit`, and `start` skipping open tracked projects and appending
  missing ones to the existing group. First confirm in the Hyprland wiki that
  window tags are documented; if not, stop and report. Do not open real windows
  on the user's desktop: build against fakes and leave a script for the
  real-window check (appending a window to an existing group) for the main
  session to run with the user's approval.
- Model: Opus, depends on library behavior still to verify.
- Footprint: `workspaces/visual_studio_code/`, `workspaces/project_picker.rb`,
  `workspaces/project_selection.rb`, READMEs,
  `tests/visual_studio_code_test.rb`.
- Depends on: 1 (shared picker, help, and README changes).
- Status: agreed.
