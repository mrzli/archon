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
- Status: in progress.
