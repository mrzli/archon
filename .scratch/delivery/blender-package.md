# Blender package queue

Branch: `add-blender`, from master `1eb0dba`.

## 1. Install Blender through setup

- **Decision:** add `'blender'` with a short comment to `repository_packages`
  in `setup/setup.rb`, next to the other desktop applications. Do not add
  `cuda`, which the package lists as optional for CUDA rendering. Do not run
  `setup.sh` or install the package.
- **Footprint:** `setup/setup.rb`.
- **Depends on:** nothing.
- **Status:** integrated.
- **Commits:** `32d9717`.
- **Times:** started 2026-12-24 13:55, integrated 2026-12-24 13:57, 2 min. Implementer 65 s.
- **Measurements:** implemented by a fork on Opus 5.6, 79,988 tokens. No restarts.
  First run of the checks passed. Review by a fresh agent on Opus 5.6: no
  findings, no fix rounds.
