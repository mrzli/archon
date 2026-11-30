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
- Status: integrated on `shell-completion`.
- Commits: 4657f1e, 20dfb59, 4244a8f, b9afa35 (rebased).
- Times: integrated 03:44; implementer 6 min 55 s, fixer 5 min 7 s.
- Measurements: Sonnet implementer; review 0 blocking, 1 major, 2 minor,
  2 nits; fixed on Opus in one round, its review 1 minor and 1 nit, fixed.

## 2. `arc` command descriptions and `__complete`

- Decision: step 2 of the design.
- Model: Opus, a refactor across the whole CLI whose description format is
  still a design detail.
- Footprint: `components/archon-cli/`.
- Depends on: 1 (agreed order; shares the contract doc).
- Status: integrated on `shell-completion`.
- Times: started 03:44, integrated 04:16; implementer 29 min 58 s.
- Measurements: Opus implementer, no restarts; review 0 blocking, 0 major,
  2 minor, 3 nits; one fix round; 2 nits left open; first checks passed.

## 3. Managed AGENTS.md for the mrzli-jslib owner folder, and its skills plan

- Decision: D1 and D2 of the mrzli-jslib handoff. Add
  `data/home/projects/personal/mrzli-jslib/AGENTS.md` from the handoff's
  draft, note in `data/AGENTS.md` that it is managed by Archon, and add a
  backlog item for the skills layout plan. Branch `jslib-owner-folder` from
  `master`, not `shell-completion`.
- Model: Haiku, documentation only.
- Footprint: `data/home/projects/`, `data/AGENTS.md`, `.scratch/backlog.md`.
- Depends on: none.
- Status: integrated on `jslib-owner-folder`; awaiting merge approval.

## 4. Skip hidden folders in project discovery

- Decision: D3 of the mrzli-jslib handoff. `WorkspaceProjects.project_directories`
  skips child folders whose names start with `.`, at every level, with a test.
  Branch `jslib-owner-folder`, after item 3.
- Model: fork of the main session, a few lines in one unit.
- Footprint: `workspaces/project_selection.rb`, `tests/workspaces_test.rb`, the
  workspaces README.
- Depends on: 3 (same branch).
- Status: integrated on `jslib-owner-folder`; awaiting merge approval.
