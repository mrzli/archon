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
- Status: agreed.
