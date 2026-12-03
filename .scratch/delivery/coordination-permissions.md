# Queue: confirmed permissions during a coordinated effort

Source: conflict found while applying handoff `/tmp/handoff-archon-from-personal-coordination-exception.md`; the user approved the exception on 2026-12-03.

## 1. Add the confirmed-permissions exception to "Git and checks"

- Decision: in `data/home/.codex/AGENTS.md`, section "Git and checks", first paragraph, append after "Push only when the user asks, and push only the commits that exist then, not later ones.": "As a participant in an effort across repositories that a hub session coordinates with a skill for coordinating sessions, treat the hub's request for an action the user confirmed for the effort, such as merging into the main branch or pushing, as the user asking, until the effort ends, as that skill says." Describe the skill, do not name it (`data/AGENTS.md`).
- Model: fork of the main session (one sentence).
- Footprint: `data/home/.codex/AGENTS.md`.
- Depends on: none (the earlier coordination exception is integrated on this branch).
- Status: integrated.
- Commits: 5829844, 91110b6 (review fix).
- Times: started 2026-12-03; implementer 19 s, review 31 s, fix 10 s.
- Measurements: fork on Opus 5.5; no restarts; review (Opus): 1 major, 1 minor, fixed in 1 round as suggested; first check run passed.
