# Queue: remove the `archon projects libs` command

Source: handoff from the mrzli-jslib `.meta` repository. The user approved
proceeding before `.meta/bin/dev` reached `.meta` `master`.

## 1. Remove `archon projects libs`

- Decision: remove the `libs` subcommand of `archon projects` (`build`,
  `graph`, `help`) and everything that exists only for it:
  - `components/archon-cli/lib/archon/commands/projects/libs/` (whole folder)
  - `Libraries::COMMAND` registration in `projects/command.rb` and
    `require_relative 'libs/libs'` in `projects/projects.rb`
  - `components/archon-cli/tests/libraries_test.rb`, and `libs` cases in
    `components/archon-cli/tests/cli_test.rb`, `components/archon-cli/tests/test_helpers.rb`,
    and `setup/tests/setup_test.rb`
  - mentions in `components/archon-cli/README.md`,
    `components/archon-cli/lib/archon/commands/projects/README.md` (the `libs`
    entry and the note that `libs` leaves dot repositories out),
    `docs/archon-cli-development.md` (Bun for `archon projects libs build`),
    and any other doc or `.scratch/` mention
  - shared helpers, such as `Projects.dot_repository?`, left with no callers
  - statements that Archon needs Bun, if nothing else needs it
- Keep: everything that serves other purposes, such as `arc projects sync`
  cloning mrzli-jslib repositories and linking `.meta/root/`. Leave
  `docs/shell-completion.md` unchanged.
- Model: cheapest tier (Haiku), a removal with no open design question.
- Footprint: the files above, plus possibly `projects/github_inventory.rb`,
  `tests/bin/gh`, and `commands/workspaces/README.md`, which mention the
  search terms.
- Depends on: none.
- Status: integrated.
- Commits: a9536de remove the projects libs command; b8ce72f apply the
  review's fixes to the libs removal.
- Times: started 2026-12-01 03:53, integrated about 04:00, ~7 min; implementer
  run 4 min 25 s.
- Measurements: Haiku, no restarts, stalls, or takeovers; Opus review found
  0 blocking, 0 major, 1 minor, 2 nits, fixed in one round on Haiku; first
  `bash tests/test.sh` run passed; 134,764 tokens.
