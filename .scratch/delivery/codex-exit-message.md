# Delivery: Codex exit message

The user approved this fix on 2026-12-30. Base commit: e673a62. Branch:
`codex-exit-message`.

## 1. One message when Codex exits early

- Cause, confirmed from a failed check's log and the code: `configure_codex`
  in `setup/codex.rb` handles an early exit only when reading a reply. When
  Codex has already exited, writing the request raises `Errno::EPIPE` first, and
  setup shows "Broken pipe".
- Decision: an early exit gives "Codex configuration writer exited before
  replying" whether a write or a read finds it. Setup still stops and shows
  Codex's log. The tests cover both cases without depending on timing.
- Footprint: `setup/codex.rb`, `setup/tests/setup_test.rb`,
  `setup/tests/commands.rb`.
- Depends on: nothing.
- Model: fork, on the session's model.
- Status: integrated.
- Commits: 272231d.
- Times: started 2026-12-30 15:24, integrated 2026-12-30 15:28, 4 min.
  Implementer 121 s.
- Measurements: fork on Opus 5.6. No restarts. Review on Opus, 33 s: no
  findings. First checks passed. 139k tokens.

## 2. Recurring local times in the UTC rule

- Decision: in the paragraph on UTC in `data/home/.agents/AGENTS.md`, replace
  the last sentence, which starts "Keep a value that is not a moment", with:

  > Keep a value that is not a moment, such as a birthday or an alarm at 7:00 every day, as a local date or time, and do not store it in UTC. When code needs the actual moment, such as when that alarm next rings, work it out then from the local value and its time zone.

  The user confirmed the meaning on 2026-12-30 and left the wording to the agent.
- Footprint: `data/home/.agents/AGENTS.md`.
- Depends on: nothing.
- Model: fork, on the session's model.
- Status: integrated.
- Commits: a41804a.
- Times: started 2026-12-30 15:26, integrated 2026-12-30 15:27, 1 min.
  Implementer 5 s, then 25 s.
- Measurements: fork on Opus 5.6. Stopped once, because the fork could not see
  the wording it was pointed to, and resumed with the text. Review on Opus,
  10 s: 1 nit, "its time zone" became "the time zone that applies", fixed in 1
  round. First checks passed. 131k tokens.
