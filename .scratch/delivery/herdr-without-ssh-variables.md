# Herdr without SSH variables queue

## 1. Start the Herdr server without the SSH login's variables

- Status: integrated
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
- Commits: 96f6dd1, 34b182e
- Times: started 2026-12-30 16:24, integrated 2026-12-30 16:28, 4 min since 2026-12-30 16:24
  (implementer 146 s, review 47 s)
- Measurements: fork on Opus 5.6, no restarts, 136k tokens. First run of the
  integration tests failed on a wrong expectation in the new test. Review on
  Opus: 1 minor (README), fixed as suggested.
