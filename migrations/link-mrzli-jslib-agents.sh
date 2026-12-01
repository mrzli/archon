#!/usr/bin/env bash

set -euo pipefail

# Run manually once on each machine, after setup has installed an Archon CLI
# with `archon projects meta`. Setup used to copy the mrzli-jslib owner folder's
# AGENTS.md, and that real file keeps the linking step from replacing it with a
# link into mrzli-jslib/.meta/root/. This removes the copy and links the entry.
# A link is left alone, and so is the copy until the meta repository provides
# the file, so the owner folder is without an AGENTS.md only briefly. Running it
# again changes nothing.
owner="$HOME/projects/personal/mrzli-jslib"
agents="$owner/AGENTS.md"

if [[ -f $agents && ! -L $agents ]]; then
  if [[ ! -f $owner/.meta/root/AGENTS.md ]]; then
    printf 'Error: %s is missing. Run "archon projects sync" first.\n' "$owner/.meta/root/AGENTS.md" >&2
    exit 1
  fi
  rm -- "$agents"
fi

archon projects meta
