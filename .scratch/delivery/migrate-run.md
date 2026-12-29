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
- Status: integrated.
- Commits: 0f9fd9a.
- Times: started 2026-12-29 09:03, integrated 2026-12-29 09:09, 6 min. The
  implementer ran 268 s.
- Measurements: implementer Opus 5.6 (fork), 268,078 tokens, no restarts. The
  review found nothing, so there were no fix rounds. The first run of the
  required checks failed in an unrelated Ctrl+C test under heavy load, and the
  second passed.
