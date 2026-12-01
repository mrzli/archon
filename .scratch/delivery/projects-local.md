# Queue: list local project paths

Source: handoff from the `mrzli-jslib/.meta` session `e09513ba/Claude-1/A6f1a`
(2026-12-01), for the planned `mrzli/project-tooling` sync.

## 1. `archon projects local`

- Decision: add a `local` subcommand to `archon projects` (alias `arc p`),
  next to `remote`, that prints the absolute path of every local repository
  under `~/projects/personal/<owner>/<repository>`, one per line, sorted the
  way the other commands sort repositories. It uses the same repository set as
  `status`, `sync`, and the other commands (`local_repositories`): every owner
  folder, dot repositories such as `mrzli-jslib/.meta` included, reserved names
  such as `.github` excluded. No options besides help. Output is only the paths,
  for scripts: when there are no repositories or the root is missing, it prints
  nothing and exits 0. Keep routing, help, and README entries alphabetical
  (`local` goes between `delete` and `meta`). Document it in the projects
  README; add it to other READMEs only where they list projects subcommands.
  Cover it in `components/archon-cli/tests/projects_test.rb`: owners, a dot
  repository, a reserved name, a non-repository folder, empty/missing root.
- Model: Haiku (contained change in one command module, decision leaves no
  design question open).
- Footprint: `components/archon-cli/lib/archon/commands/projects/command.rb`,
  `projects.rb`, `README.md`; `components/archon-cli/README.md`; root
  `README.md` only if it lists subcommands; `components/archon-cli/tests/`.
- Depends on: none.
- Status: integrated.
- Commits: ac579c9.
- Times: started 15:34, integrated 15:38, 4 min; implementer run 2 min 42 s.
- Measurements: Haiku, no restarts, stalls, or takeovers; Opus review: 0
  blocking, 0 major, 1 minor (fixed), 1 nit (left: no test for stray
  options); 1 fix round, not escalated; first check run passed; 102k tokens.
