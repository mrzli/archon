# Remove Todo Tree queue

Branch: `remove-todo-tree`, from master `77bbd88`.

## 1. Remove the Todo Tree extension

- **Decision:** remove `gruntfuggly.todo-tree` from
  `data/vscode-extensions.txt`, and add
  `migrations/uninstall-todo-tree.sh`, which the user runs once on each machine.
  It uninstalls the extension with
  `code --uninstall-extension gruntfuggly.todo-tree`, and succeeds without
  changing anything when the extension is not installed. Version 0.0.226 cannot
  find the ripgrep that VS Code 1.151.1 bundles, and the user does not need it.
- **Model:** a fork of the session, because the change is a few lines.
- **Footprint:** `data/vscode-extensions.txt`,
  `migrations/uninstall-todo-tree.sh`.
- **Depends on:** nothing.
- **Status:** in progress.
- **Times:** started 2026-12-24 21:26.
