# Shell completion delivery queue

Design: [shell-completion.md](../design/shell-completion.md). User branch:
`shell-completion`.

## 1. Bashrc completion function, contract, and git aliases

- Decision: step 1 of the design. In `data/home/.config/archon/bashrc`, add
  the generic completion function registered for `dev`, `arc`, and
  `archon` per the agreed contract; document the contract in
  `docs/shell-completion.md` with a pointer comment in the bashrc; add the
  generic git alias completion registered for every alias whose text is plain
  `git` words. Tests run real completion in a non-interactive shell.
- Model: Sonnet, shell code with several edge cases and a settled design.
- Footprint: `data/home/.config/archon/bashrc`, `docs/shell-completion.md`,
  tests for the bashrc (under `setup/tests/` or `tests/`).
- Depends on: none.
- Status: in progress, started 03:30.

## 2. `arc` command descriptions and `__complete`

- Decision: step 2 of the design.
- Model: to choose when it starts.
- Footprint: `components/archon-cli/`.
- Depends on: 1 (agreed order; shares the contract doc).
- Status: agreed.
