# Queue: cover the hub role in the coordination exception

Source: handoff `/tmp/handoff-archon-from-personal-coordinate-hub-role.md` (2026-12-03), from a session in `~/projects/personal`.

## 1. Extend the handoff exception to the hub

- Decision: in `data/home/.codex/AGENTS.md`, section "Other repositories", replace the final paragraph ("While the session is a participant in an effort across repositories that another session, the hub, coordinates ...") with: "While the session takes part in an effort across repositories that runs with a skill for coordinating sessions, send the changes this section would hand off by message instead of writing handoffs, as that skill says. A participant sends them to the hub, the session that started the effort, and the hub sends them to the participant that owns the repository. A repository without a live session still gets a handoff. Write handoffs again once the hub announces that the effort has ended." The skill stays described, not named, because `data/AGENTS.md` keeps the global file free of skill names. The user reviews the wording afterward.
- Model: fork of the main session (one paragraph).
- Footprint: `data/home/.codex/AGENTS.md`.
- Depends on: none.
- Status: in progress.
- Commits:
- Times: started 2026-12-03.
- Measurements:
