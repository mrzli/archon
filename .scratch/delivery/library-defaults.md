# Queue: allow defaults in a library's public functions

Source: handoff from the mrzli-jslib `.meta` repository
(`/tmp/handoff-archon-from-.meta-library-defaults.md`).

## 1. Add the library-defaults sentence to the global rules

- Decision: in `data/home/.codex/AGENTS.md`, section "Code design", in the
  paragraph that begins "Define defaults once, near the program's entry
  point", add after "even with a default argument." a sentence with this
  meaning: a library has no entry point of its own, so its public functions
  are where its defaults live; a public function may give a trailing
  parameter a default argument, documented as part of its contract. Wording
  may follow the file's style; the meaning is fixed. Inner functions keep the
  strict rule.
- Model: fork of this session, a one-sentence change with no open design
  question.
- Footprint: `data/home/.codex/AGENTS.md` only.
- Depends on: none.
- Status: integrated on `library-defaults`; not yet in `master`.
- Commits: c296646 allow documented defaults in a library's public functions;
  234f0ae reconcile the fill-in rule with library defaults.
- Times: started 2026-12-01 10:24, integrated 10:25, ~1 min; fork run 14 s,
  review 18 s.
- Measurements: fork of this session (Opus), no restarts, stalls, or
  takeovers; Opus review found 0 blocking, 0 major, 1 minor, 1 nit; one fix round, in
  the main session; first `git diff --check` run passed; 66,739 tokens.
- Review fix: the user accepted the minor finding; the next paragraph now
  says the unit never fills a gap itself "apart from a library's public
  defaults described above".
