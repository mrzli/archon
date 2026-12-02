# Personal root workspace queue

Branch: `workspaces-personal-root`, base `79dff9bdb573f8dac2a2d317fbfd076a50804232`.

## 1. List `~/projects/personal` itself as a workspace project

- Decision: workspace project discovery (`WorkspaceProjects.discover_projects`
  in `components/archon-cli/lib/archon/commands/workspaces/project_selection.rb`)
  also lists `~/projects/personal` itself as a project when it is a real
  directory (not a symlink), so a Herdr, tmux, or VS Code workspace can open the
  AI tool at the root of all personal projects for syncs across owners. It sorts
  by path components like the rest, so it lands directly above its owners. Its
  checklist label is `personal`; Herdr and tmux name it `personal` from its
  folder name as for any project. Missing `~/projects/personal` still lists
  nothing. Update the workspaces README, the help texts that describe
  discovery (`workspaces.rb`, `visual_studio_code.rb`), and the tests
  (`tests/workspaces_test.rb`, and `tests/test-install-layout.sh` if its
  expected list changes). Implemented by a fork of the main session (small
  change, no open design question).
- Footprint: `project_selection.rb`, `workspaces.rb`,
  `visual_studio_code/visual_studio_code.rb`, `workspaces/README.md`,
  `tests/workspaces_test.rb`, possibly `tests/test-install-layout.sh` and
  other tests that assert the discovered list.
- Depends on: none.
- Status: integrated.
- Commits: `68e57a8`, `e63ae5d`.
- Times: started 2026-12-02 23:22, integrated 23:29 (7 min); implementer 3.2 min plus 2.6 min for fixes, review 0.4 min.
- Measurements: fork on the session model (Opus 5.5); no restarts or takeovers; review 0 blocking, 0 major, 1 minor, 1 nit, fixed in one round; first check run failed (4 tests with outdated expected lists); the Herdr restart integration test failed on the fix commit and on the base, as backlog 6 describes; 96k + 104k tokens.
