# Projects command

Manage Git repositories at the fixed
`~/projects/personal/<owner>/<repository>` layout:

```sh
archon projects <command>
```

Other files and directories under `~/projects/personal` are ignored.

## Dot repositories

A repository whose name starts with `.`, such as `mrzli-jslib/.meta`, holds
its owner's shared infrastructure rather than a project. Every command treats
it like any other repository, and the `archon workspaces` project picker lists
it.

No repository may use these reserved names, because tools or GitHub give them
a meaning inside an owner folder: `.agents`, `.claude`, `.codex`, `.git`,
`.github`, and `.vscode`. Names are matched case-insensitively. `sync` never
clones a GitHub repository with a reserved name and reports it as skipped.
`remote` marks it as not synced. Local folders with these names are ignored.

## Meta repositories

An owner's `.meta` repository, such as `mrzli-jslib/.meta`, may contain a
`root/` folder. Each top-level entry of `<owner>/.meta/root/`, such as
`AGENTS.md` or `.claude/`, appears in the owner folder as a symbolic link to
that entry, such as `AGENTS.md -> .meta/root/AGENTS.md`. Nothing deeper is
linked, so changes inside an entry take effect as soon as the meta repository
is pulled, and editing a linked file edits the file in the meta repository.

`meta` links the entries, and `sync` does the same after updating
repositories:

- A missing link is created.
- A link that points into `.meta/root/` belongs to Archon. It is repaired when
  it points to the wrong entry and removed when its entry no longer exists.
- A file, folder, or other link in the way is never replaced. It is reported,
  and the command exits with `1`. Move it away to link the entry.
- An owner without `.meta/root/` gets no links.

When `prune` or `delete` removes a `.meta` repository, it also removes that
owner's links.

## Commands

- `delete`: permanently delete every managed local repository after listing
  the targets and requiring confirmation. Use `--dry-run` to inspect them.
- `local`: print the absolute path of every local repository, one per line,
  in the same order and with the same repositories as `status` and `sync`,
  including dot repositories and excluding reserved names. Prints nothing and
  exits with `0` when there are no repositories or the `~/projects/personal`
  folder is missing. The output contains only paths, so scripts can read it.
- `meta`: link the entries of each `<owner>/.meta/root/` into the owner folder,
  without network access. Use it after pulling a meta repository by hand or to
  repair links. Use `--dry-run` to list the changes. See
  [meta repositories](#meta-repositories).
- `prune`: delete repositories absent from the filtered GitHub inventory, with
  inventory revalidation and the same confirmation safeguards. Use `--dry-run`
  to inspect them.
- `refresh-list`: regenerate the repository list in `mrzli/repos`, then commit
  and push it, by running that repository's `npm run refresh`. Requires npm,
  the repository cloned locally, and Git access to push to it. Exits with `1`
  when the repository is missing or the refresh fails.
- `remote`: list repositories owned by the authenticated GitHub user and owned
  organizations after configured exclusions.
- `secrets`: generate `.env` files from `.env*.template` files and a central
  secrets store. See [secrets](./secrets/README.md).
- `status`: show branch state, working-tree changes, stashes, and commits ahead.
  Add `--fetch` to refresh remote-tracking information first. Exits with `1`
  when a repository cannot be inspected or has a warning, such as a missing
  upstream branch or a failed fetch; local changes alone do not affect it.
- `sync`: fetch and fast-forward clean repositories and clone missing
  repositories over SSH, then link meta repository entries like `meta`.
  Failures do not prevent remaining repositories from being processed. If
  the GitHub inventory cannot be listed, existing repositories are still
  updated, nothing is cloned, and the command exits with `1`.
- `help`: show global help or detailed help for one command.

```sh
archon projects sync
archon projects status --fetch
archon projects prune --dry-run
archon projects help sync
```

Remote operations require GitHub CLI authentication. Organization and
`owner/repository` exclusions are matched case-insensitively.
