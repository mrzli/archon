# Workspace edit delivery queue

Design (the separate `edit` action of items 1 and 2 was folded into `start`
by item 4): [workspace-start-sync.md](../design/workspace-start-sync.md). User branch:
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
- Added by the user during review: open managed workspaces whose folder is
  gone are shown pre-checked as "(missing)"; unchecking closes them; never
  reopened.
- Status: integrated.
- Commits: 63384ca ca2e8c0 9fe88e6 91e7e9f 22b9935 5d5fab5 d62fa88 f66a4f9.
- Times: started 18:59, integrated 19:29; implementer 11 min 29 s, fixer 16 min 23 s.
- Measurements: Sonnet implementer, no restarts; first review 0 blocking,
  2 major, 2 minor, 3 nits; majors fixed on Opus in one round, its reviews
  found 5 minor and 2 nits, then 1 minor and 1 nit, all fixed; implementer's
  first checks passed.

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
- Status: in progress, started 19:29.

## 3. Skill-choice rule wording

- Decision: replace the first paragraph of `data/home/.codex/AGENTS.md` with
  the approved B1 wording (best-fitting skill, compare all candidates'
  descriptions including what they say about each other, a suggested skill is
  one candidate). Goes to `master` on its own branch, not `workspace-edit`.
- Model: fork of the main session, a few lines in one file.
- Footprint: `data/home/.codex/AGENTS.md`.
- Depends on: none.
- Status: integrated into master.
- Commits: 737cb5a, 202ff78.
- Times: started 19:03, integrated 19:04; implementer 24 s.
- Measurements: fork of the session; review found nothing; checks passed first run.

## 4. Fold `edit` into `start`

- Decision: implement the "Decision" and "Visual Studio Code" sections of
  `.scratch/design/workspace-start-sync.md`. Remove the `edit` action on all
  backends and give `start` its behavior: pre-check open projects when
  running, otherwise the saved selection; open, close with confirmation,
  "(missing)" entries, failed opens skipped, close the calling workspace last;
  attach as before; VS Code skips the workspace prompt while a tracked group is
  open. Update help, READMEs, and tests.
- Model: Sonnet, a restructuring across several units with a settled design.
- Footprint: `components/archon-cli/lib/archon/commands/workspaces/` and its
  READMEs, `components/archon-cli/tests/`.
- Depends on: 1, 2.
- Status: integrated.
- Commits: ce7dd76, 6dc74df, 807687e.
- Times: started 19:58, integrated 20:26; implementer 14 min 16 s, fixer 13 min 23 s.
- Measurements: Sonnet implementer, no restarts; review 1 blocking, 1 major,
  3 minor, 2 nits; fixed on Opus in one round, its review found 3 minor and
  1 nit, fixed in one round; implementer's first checks passed.
