# Delivery: time in UTC

Source: the handoff from nereus on a global rule for time in UTC. The user
approved items 1 and 2 on 2026-12-30, and approved leaving the sentence on
Temporal out of the global instructions, since the project template gets it.

Base commit: 99fdcea. Branch: `time-in-utc`.

## 1. The rule in the global instructions

- Decision: add this paragraph to "Code design" in
  `data/home/.agents/AGENTS.md`, after the paragraph that starts "Define
  defaults once":

  > Store, compare, and calculate with moments in time in UTC, or as a count since 1970. Convert to a local time zone only where a person's local time matters: in text that a person reads, as the last step, or to find which local day a moment falls on. Pass in the time zone and the language like any other dependency. Keep a value that is not a moment, such as a birthday or an alarm at 7:00 every day, as a local date or time, and do not convert it to UTC.

- Footprint: `data/home/.agents/AGENTS.md`.
- Depends on: nothing.
- Model: fork, on the session's model.
- Status: integrated.
- Commits: b1687a4.
- Times: started 2026-12-30 15:00, integrated 2026-12-30 15:02, 2 min.
  Implementer 12 s, plus 10 s for the fix.
- Measurements: fork on Opus 5.6. No restarts. Review on Opus, 16 s: 1 minor,
  1 nit. The nit, the paragraph's place, was fixed in 1 round. The minor, on
  finding the next occurrence of a recurring local time, extends the approved
  wording and waits for the user. First checks passed. 86k tokens.

## 2. Migration times in UTC

- Decision: `arc migrate run` stores `finished_at` in UTC, such as
  `2026-03-04T04:06:07Z`. `arc migrate status` converts each time to the
  machine's local time zone as the last step before showing it, in the same
  format as now. The conversion is passed in from `run_migrate`, as the clock
  is. Existing records with an offset stay readable without conversion code,
  since `Time.iso8601` reads both. Tests cover the stored UTC value, the shown
  local time, and a record with another offset.
- Footprint: `components/archon-cli/lib/archon/commands/migrate/migrate.rb` and
  its `README.md`, `components/archon-cli/tests/migrate_test.rb`, and the
  example record in `setup/tests/setup_test.rb`.
- Depends on: nothing.
- Model: fork, on the session's model.
- Status: integrated.
- Commits: fd9bf27.
- Times: started 2026-12-30 15:00, integrated 2026-12-30 15:17, 17 min.
  Implementer 114 s.
- Measurements: fork on Opus 5.6. No restarts. Review on Opus, 19 s: 1 nit, on
  the README's wording, fixed in 1 round. First checks passed. After the rebase,
  the setup test "Codex configuration failures stop setup" failed once with a
  broken pipe, a timing problem that existed before. It then passed in 12
  repeated runs and in the final full run. 102k tokens.
