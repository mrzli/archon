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
- **Status:** integrated.
- **Commits:** `0feae8a`.
- **Times:** started 2026-12-24 21:26, integrated 2026-12-24 21:28,
  2 min. Implementer 66 s.
- **Measurements:** implemented by a fork on Opus 5.6, 83,452 tokens. No
  restarts. First run of the checks passed. Review by a fresh agent on Opus: 1
  nit, an unwrapped commit message body, left as it is.
