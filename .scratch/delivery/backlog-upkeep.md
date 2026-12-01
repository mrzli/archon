# Queue: backlog upkeep rule

Source: handoff from the `mrzli-jslib/.meta` session (2026-12-01),
`/tmp/handoff-archon-from-.meta-backlog-upkeep.md`.

## 1. Keep a project's backlog current as work finishes

- Decision: add a rule to the "Project knowledge" section of
  `data/home/.codex/AGENTS.md`: when a project has a backlog, and work
  finishes an item in it or changes what an item describes, update that item
  in the same change, and before merging, check the backlog for other items
  the work made outdated. The rule applies only when the project has a
  backlog (user's addition to the handoff); do not ask agents to create one.
  Fit the wording to the section's text with the `writing-agents` skill;
  place it where it reads best in the section, likely after the `.scratch/`
  paragraph.
- Model: fork of the main session (a few lines in one file, no open design
  question).
- Footprint: `data/home/.codex/AGENTS.md`.
- Depends on: none.
- Status: integrated.
- Commits: b7ba490, 84e624d.
- Times: started 20:49, integrated 20:50, about 1 min; implementer run 18 s;
  review 25 s.
- Measurements: fork on the session's model (Opus), no restarts, stalls, or
  takeovers; Opus review: 0 blocking, 0 major, 1 minor, 2 nits, all applied
  as suggested in one round, not escalated; first check run passed; 69k
  tokens.
