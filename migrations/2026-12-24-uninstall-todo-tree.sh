#!/usr/bin/env bash

set -euo pipefail

# Uninstalls the Todo Tree extension from VS Code, which setup no longer
# installs. `arc migrate` runs it once on each machine; setup does not run it.
# It is safe to repeat.

extension=gruntfuggly.todo-tree

# The assignment stops the script when VS Code cannot list its extensions, so a
# failure does not look like a missing extension.
installed=$(code --list-extensions)

if grep -qixF -- "$extension" <<< "$installed"; then
  code --uninstall-extension "$extension"
else
  printf '%s is not installed; nothing to do.\n' "$extension"
fi
