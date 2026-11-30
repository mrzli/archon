# Shell completion delivery queue

Design: [shell-completion.md](../design/shell-completion.md). User branch:
`shell-completion`.

## 1. Bashrc completion function, contract, and git aliases

- Decision: step 1 of the design. In `data/home/.config/archon/bashrc`, add
  the generic completion function registered for `dev`, `arc`, and
  `archon` per the agreed contract; document the contract in
  `docs/shell-completion.md` with a pointer comment in the bashrc; add the
  generic git alias completion registered for every alias whose text is plain
  `git` words. Tests run real completion in a non-interactive shell.
- Model: Sonnet, shell code with several edge cases and a settled design.
- Footprint: `data/home/.config/archon/bashrc`, `docs/shell-completion.md`,
  tests for the bashrc (under `setup/tests/` or `tests/`).
- Depends on: none.
- Status: in progress, started 03:30.

## 2. `arc` command descriptions and `__complete`

- Decision: step 2 of the design.
- Model: to choose when it starts.
- Footprint: `components/archon-cli/`.
- Depends on: 1 (agreed order; shares the contract doc).
- Status: agreed.

## 3. Managed AGENTS.md for the mrzli-jslib owner folder, and its skills plan

- Decision: D1 and D2 of the mrzli-jslib handoff. Add
  `data/home/projects/personal/mrzli-jslib/AGENTS.md` from the handoff's
  draft, note in `data/AGENTS.md` that it is managed by Archon, and add a
  backlog item for the skills layout plan. Branch `jslib-owner-folder` from
  `master`, not `shell-completion`.
- Model: Haiku, documentation only.
- Footprint: `data/home/projects/`, `data/AGENTS.md`, `.scratch/backlog.md`.
- Depends on: none.
- Status: in progress, started 03:37.

## 4. Skip hidden folders in project discovery

- Decision: D3 of the mrzli-jslib handoff. `WorkspaceProjects.project_directories`
  skips child folders whose names start with `.`, at every level, with a test.
  Branch `jslib-owner-folder`, after item 3.
- Model: fork of the main session, a few lines in one unit.
- Footprint: `workspaces/project_selection.rb`, `tests/workspaces_test.rb`, the
  workspaces README.
- Depends on: 3 (same branch).
- Status: in progress, started 03:37.
