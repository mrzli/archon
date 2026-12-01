# Delivery queue: owner folders from their `.meta` repository

Branch `meta-linking`, based on `d7f9226`. Source: the handoff
`handoff-archon-from-mrzli-jslib-meta-linking.md` from the `mrzli-jslib`
side, approved by the user on 2026-12-01.

## 1. Link `<owner>/.meta/root/` entries into owner folders

Decision:

- A meta repository `<owner>/.meta` may contain `root/`. For each top-level
  entry of `<owner>/.meta/root/`, Archon creates one symbolic link in the
  owner folder `~/projects/personal/<owner>/` pointing at that entry. Nothing
  deeper is linked.
- Linking step rules: create a missing link; repair a link Archon owns that
  points to the wrong target; remove Archon-owned links whose entry no longer
  exists; never replace a real file or folder, report it instead; owners
  without `.meta/root/` get nothing. A link is Archon's when it points into
  `<owner>/.meta/root/`.
- `arc projects sync` runs the linking step after cloning and pulling.
- `arc projects prune` and `arc projects delete` remove the owner's links when
  they remove a `.meta` repository.
- New command `arc projects meta` runs only the linking step, locally, without
  network access. Follow the existing commands' conventions for help, output,
  and a dry-run option.
- Nothing in Archon names `mrzli-jslib` for this feature. `projects libs`
  keeps naming it; that is a separate topic.
- Docs: projects README and help.

Model: Opus, because collision reporting and command conventions leave
design details open.

Footprint: `components/archon-cli/lib/archon/commands/projects/`
(`command.rb`, `projects.rb`, `sync_workflow.rb`, `destructive_workflows.rb`,
`README.md`, a new unit for linking), `components/archon-cli/tests/`
(`projects_test.rb`, `git_workflows_test.rb`), shell completion if commands
are listed there.

Depends on: none. Status: integrated.

Commits: cb4d6ba, e50404a (review fixes, shared with item 2).
Times: started 02:33, integrated 02:45, 12 min; implementer run 8 min 17 s
for items 1 and 2 together.
Measurements: Opus, no restarts or stalls; Opus review found 0 blocking,
0 major, 2 minor, 2 nits, fixed in one round on Opus; first check run
passed; 133k tokens for the chain.

## 2. Stop copying the owner folder `AGENTS.md`

Decision:

- Remove `data/home/projects/personal/mrzli-jslib/AGENTS.md` and its empty
  parent folders from the overlay, and update what expects it, such as the
  install layout test.
- Add a one-time migration under `migrations/` that removes the real
  `~/projects/personal/mrzli-jslib/AGENTS.md` copy setup placed, so the
  linking step can create the link. The `.meta` side already has
  `root/AGENTS.md`. The migration should leave a link alone and run the
  linking step (`arc projects meta`) afterwards, or tell the user to, so the
  folder is without an `AGENTS.md` only briefly.

Model: Opus, as a chain with item 1.

Footprint: `data/home/projects/`, `migrations/`,
`components/archon-cli/tests/test-install-layout.sh`, docs naming the copied
file.

Depends on: 1. Status: integrated.

Commits: f50aca2, ab0382f. Times and measurements: see item 1.
