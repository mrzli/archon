# Queue: coordination exception to the handoff rule

Source: handoff `/tmp/handoff-archon-from-personal-coordination-exception.md` (2026-12-03), from a session in `~/projects/personal`.

## 1. Add the coordination exception to "Other repositories"

- Decision: in `data/home/.codex/AGENTS.md`, section "Other repositories", add a final paragraph after the one on files another repository manages: "While the session takes part in an effort across repositories that a hub session coordinates, with a skill for coordinating sessions, report such changes to the hub by message instead of writing handoffs, as that skill says. Write handoffs again once the hub announces that the effort has ended." The skill is described, not named (`coordinate`), because `data/AGENTS.md` keeps the global file independent of any skill collection, which overrides the handoff's request to name it. The paragraph covers both the general handoff rule and the managed-file rule.
- Model: fork of the main session (small change, one paragraph).
- Footprint: `data/home/.codex/AGENTS.md`.
- Depends on: none.
- Status: integrated.
- Commits: 60113c7, a0d4d5f (review fix).
- Times: started 2026-12-03; implementer 16 s, review 25 s, fix 8 s.
- Measurements: fork on Opus 5.5; no restarts; review (Opus): 1 major, fixed in 1 round as suggested; first check run passed.
