# Delivery queue: global rules from the skills text review

Branch `global-rules-review`, based on `2d295c0`. Source: the handoff
`handoff-archon-from-skills-global-rules-review.md` from the skills
repository, passed in by the user on 2026-12-01. The skills repository's
record is `.scratch/skills/2026-12-01-text-review.md`, items 6, 16, 46, 47
and 48.

## 1. Five clarifications to `data/home/.codex/AGENTS.md`

Decision: apply the five changes the handoff describes, in the wording and
placement that fit the file, each kept short:

1. Run cheap required steps without asking: a step a project rule requires
   that is quick and changes nothing or is easy to undo runs without asking,
   even when it seems redundant, reported afterward in one line. Ask only when
   skipping is a real option worth the user's attention. Destructive steps keep
   the usual confirmation.
2. Documentation-only for merging without asking means text that only
   describes something (backlog note, README, record of a decision already
   made). Text agents follow as instructions (skills, `AGENTS.md`, files
   `AGENTS.md` points to as rules) merges only when the user asks, like code.
3. Adding or updating a backlog note or other work-in-progress record needs no
   review wherever it lives, and merges right away under the documentation
   exception. A review is still needed when it records a decision as made, or
   removes or rewrites items the user did not ask to change. Other
   documentation-only changes keep their review. Make the two sentences in
   "Git and checks" say this together.
4. Delegating: cheapest capable model for a lookup; most capable model for an
   investigation whose answer decides a design.
5. The delegating agent chooses the skill for delegated work the same way and
   names it in the brief, unless the skill whose workflow it follows says how
   its helpers choose, such as `queue-work`.

Model: Sonnet, because each change needs judgment about wording and placement
in a dense instruction file.

Footprint: `data/home/.codex/AGENTS.md` only.

Depends on: none. Status: integrated.

Commits: 3773fe2, 011c3c7, 3d6612f.
Times: started 03:13, integrated 03:15; implementer run 1 min 11 s.
Measurements: Sonnet, no restarts or stalls; Opus review found 0 blocking,
1 major, 1 minor, 2 nits; the fix ran on Opus and its review found 1 minor
and 3 nits (one outside the change), fixed in a second round and reviewed
clean; first check run passed; 59k tokens.
