# Queue: cover the hub role in the coordination exception

Source: handoff `/tmp/handoff-archon-from-personal-coordinate-hub-role.md` (2026-12-03), from a session in `~/projects/personal`.

## 1. Extend the handoff exception to the hub

- Decision: after the user's wording review, replace the coordination paragraph at the end of "Other repositories" in `data/home/.codex/AGENTS.md` with a general exception: "When a skill you follow passes on changes for another repository in another way, such as by message to another session, do as it says instead of writing a handoff." Remove the participant permissions sentence from "Git and checks", because the user's confirmation in the participant's window already counts as the user asking. No skill is named (`data/AGENTS.md`).
- Model: fork of the main session (one paragraph).
- Footprint: `data/home/.codex/AGENTS.md`.
- Depends on: none.
- Status: integrated.
- Commits: dcb5a67, 1a5aa0e, d2db19f, 932c2c2, plus the review fix.
- Times: started 2026-12-03; review 1 min (1 minor, 1 nit, fixed as suggested).
- Measurements: fork on Opus 5.5 for the first wording, later wording edits in the main session after the user's review; first check run passed.
