# mrzli-jslib libraries

These instructions apply only to sessions started in this folder. Inside a
library, its own `AGENTS.md` governs.

This file is managed by Archon. Change it in the Archon repository, not here,
because setup overwrites local changes.

This folder is not a Git repository. Each subfolder is a separate Git
repository for one `@mrzli-jslib/*` package. Follow each repository's own rules
for branches, commits, and checks.

Each library keeps its own conventions in its own `AGENTS.md`, and the libraries
stay self-contained. When asked to keep them in sync, compare their conventions
and tooling by hand. Ask before aligning a difference, because some differences
are intentional.

Run `arc projects libs build` to build the local packages in dependency order.
Run `arc projects libs graph` to show how they depend on each other.
