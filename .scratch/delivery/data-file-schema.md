# Data file schema preference

Branch: `data-file-schema`, from master `74eb25b`.

Source: a handoff from the nereus repository, which the user passed in.

## 1. Add the data file schema preference

- **Decision:** In `data/home/.agents/AGENTS.md`, section "Code design", add
  one paragraph right after the one that starts with "Give data with a
  different role its own type". It says to prefer a schema that is independent
  of the data when designing or changing the format of a structured data file.
  Use the handoff's text, adjusted to the file's style only where the meaning
  stays. Keep when it applies, what it prevents, and the example with both
  forms. It stays a preference, and its reasons for using names as keys stay
  examples, not a closed list. Runs in a fork, since it is a small change.
- **Footprint:** `data/home/.agents/AGENTS.md`.
- **Depends on:** nothing.
- **Status:** integrated. Its two design findings became item 2.
- **Commits:** `fa374f5`.
- **Times:** started 2026-12-27 16:53, integrated 2026-12-27 16:54, 1 min.
  Implementer 16 s, review 15 s.
- **Measurements:** implemented by a fork on Opus 5.6, 68,800 tokens. No
  restarts. First run of the checks passed. Review by a fresh agent on Opus,
  50,092 tokens: no defects, 2 minor design findings on the handoff's own text.

## 2. Close two gaps in the wording

- **Decision:** In the paragraph item 1 added, make two replacements and change
  nothing else. Runs in a fork, since it is a small change.
  - "a plain lookup table from a key to one value" becomes "a plain lookup
    table whose entries will only ever hold one value".
  - "Change the schema only when the structure has to hold a new kind of
    information." becomes "Change the schema when the structure has to hold a
    new kind of information or when the structure itself improves, not to fit a
    change of the data."
- **Footprint:** `data/home/.agents/AGENTS.md`.
- **Depends on:** item 1.
- **Status:** integrated.
- **Commits:** `a6109b1`.
- **Times:** started 2026-12-27 16:55, integrated 2026-12-27 16:56,
  1 min. Implementer 11 s, review about 11 s.
- **Measurements:** implemented by a fork on Opus 5.6, 78,998 tokens. No
  restarts. First run of the checks passed. Review by a fresh agent on Opus: no
  findings.
