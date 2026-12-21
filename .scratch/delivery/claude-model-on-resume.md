# Queue: Claude Code sessions resume on the current Opus

Requested by the hub session "Trading lab handoff file" on 2026-12-21, for the
user. Merging into `master` and pushing wait for the user's word.

## 1. Setup sets `ANTHROPIC_MODEL` to `opus` in Claude Code's settings

Status: integrated into `master` and pushed.

Decision:

- `arc agents restart` resumes conversations with `--resume`, and Claude Code
  keeps a resumed session on the model it was saved on. After the update to
  2.1.354, all sessions came back on Opus 5.5 instead of the user's default,
  Opus 5.6.
- Documentation: <https://code.claude.com/docs/en/model-config>, "Which model
  a resumed session uses", says "To resume on a model you choose, pass
  `--model` or set `ANTHROPIC_MODEL`." <https://code.claude.com/docs/en/env-vars>
  says "a variable in a settings file applies every time `claude` runs." The
  `opus` alias moves to newer Opus versions over time.
- `configure_claude_settings` in `setup/setup.rb` also sets
  `env.ANTHROPIC_MODEL` to `opus` in `~/.claude/settings.json`. It merges this
  one variable into an existing `env` object and keeps the other variables
  there. The other managed keys stay merged at the top level as now. When the
  managed keys and the managed variable already match, setup changes nothing
  and logs that it skipped.
- Known side effect, which the user accepted: a session switched to another
  model with `/model` returns to Opus at its next restart.
- Tests in `setup/tests/setup_test.rb`: the variable is set, an existing `env`
  keeps its other variables, and repeat runs leave one variable.
- Docs: update any doc that describes these settings. None was found besides
  the code's comments.
- Model: Haiku, a contained change in one function and its test. Review model:
  Sonnet, plus an Opus review as the trial requires.

Footprint: `setup/setup.rb` (`configure_claude_settings`),
`setup/tests/setup_test.rb`.

Depends on: none.

Times: started 2026-12-21 22:07, reviewed and ready 22:13 (6 min); the
implementer ran about 6 min over three runs, and the Opus review took under a
minute.

Commits: 3369671.

Measurements: Haiku implementer, no restarts, stalls, or takeovers. First
check run passed. Sonnet review of the first commit: 1 minor, 2 nits (one
fixed by the implementer). Opus review of all commits: 2 minor, 1 nit, none
the Sonnet review missed in substance except the untested fresh-home case.
Two fix rounds on Haiku, both applying the reviewers' suggestions exactly.
Implementer tokens: about 107,000 over three runs.
