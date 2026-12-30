# Herdr without SSH variables queue

## 1. Start the Herdr server without the SSH login's variables

- Status: in progress
- Decision: agreed on 2026-12-30. When Archon starts its Herdr server, it
  removes `SSH_CONNECTION`, `SSH_CLIENT` and `SSH_TTY` from the server's
  environment, next to the `HERDR_*` variables it already removes, so the SSH
  badge never shows in those panes because of how the server was started.
  `SSH_AUTH_SOCK` stays, because Git and SSH use it. Herdr's tab bar shows the
  hostname instead. The missing badge for a viewer over SSH is accepted.
- Footprint: `components/archon-cli/lib/archon/commands/workspaces/herdr/herdr.rb`
  and its tests, and docs that describe the server's environment, if any
- Depends on: none
- Model: fork on the session's model, a small change
- Times: started 2026-12-30 16:24
