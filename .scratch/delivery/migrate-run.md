# A subcommand for running migrations

## 1. `arc migrate run`

- Decision, agreed by the user on 2026-12-29: `arc migrate run` runs the waiting
  migrations. `arc migrate` alone runs nothing and prints "Missing command."
  with the help, as the other command groups do. `arc migrate status` stays.
  Remove the special case in `shared/command_line.rb` that lets a group run
  without a subcommand. The message at the end of setup, the root `AGENTS.md`,
  the READMEs, and the docs say `arc migrate run`. The two migration files stay
  unedited, since a machine may have run them.
- Model: a fork of the main session, since the change is small.
- Footprint: `components/archon-cli/`, `setup/setup.rb` and its tests,
  `AGENTS.md`, `README.md`, and `docs/archon-cli-development.md`.
- Depends on: nothing.
- Status: in progress.
- Started: 2026-12-29 09:03.
