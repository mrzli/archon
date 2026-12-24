# Line count queue

Branch: `add-line-count`, from master `398c51a`. One agent implements both
items in order, because item 2 runs the script from item 1.

## 1. Add the line-count script

- **Decision:** add `scripts/count-lines.rb`, a standalone Ruby script using
  only the standard library, which reports how much code the user committed per
  day. It only reads repositories.
  - **Repositories:** every Git repository under `~/projects`, found by its
    `.git` directory, so linked worktrees are skipped. Do not descend into
    `node_modules`. `--root DIR` replaces the default and may repeat.
  - **Commits:** non-merge commits on local and remote-tracking branches since
    2026-10-06, the day the user started using Claude, by the author email in
    the global Git configuration. Use the author date in local time. Count each
    hash once across all repositories.
  - **Kinds:** code, tests, docs, and ignored, by the rules of the prototype's
    `kind` function. Its `research` and `other` kinds are both ignored.
    Detect renames, so a pure move adds nothing.
  - **Measures:** commits, code added, tests added, code and tests deleted, net,
    new lines, docs added, and the share of commits with a Claude co-author.
    A line is new when its stripped text is longer than 3 characters and has not
    appeared earlier, in date order, in any repository since 2026-10-06.
  - **Output:** plain text tables: totals per month with averages per calendar
    day, totals per repository, the 15 commits that added the most, and one row
    per day, including days without commits. `--since DATE` limits what is
    reported, while new lines are still judged against everything since
    2026-10-06. `--csv FILE` also writes the daily rows. `--help` explains the
    options.
  - **Failures:** a repository that Git cannot read stops the script with an
    error that names it, rather than giving a total that is too low.
  - **Speed:** read the repositories in parallel, with a bounded number of Git
    processes. A full run should take about a minute or less.
  - **Tests:** `tests/count_lines_test.rb`, with temporary repositories. Add
    `scripts/` to the Ruby syntax checks in `tests/test.sh`.
- **Prototype:** a Python version, which stays outside the repository. Its total
  for October 6 to December 23 is 1,140,453 code and test lines added in the
  repositories on this machine, for comparing with the script.
- **Model:** Sonnet, a new contained script whose rules are settled but which
  needs judgment in parsing Git output.
- **Footprint:** `scripts/count-lines.rb`, `tests/count_lines_test.rb`,
  `tests/test.sh`.
- **Depends on:** nothing.
- **Status:** integrated.
- **Commits:** `68dedfc`, `71e11d6`.
- **Times:** started 2026-12-24 19:39, integrated 2026-12-24 19:48, 9 min. Implementer 532 s for
  both items.
- **Measurements:** implemented by Sonnet, 120,114 tokens for both items. No
  restarts. First run of the checks passed. Review of both items by a fresh agent
  on Opus 5.6: 2 minor findings and 4 nits, one fix round. One nit is left open: a
  shallow clone would overcount, and no repository on this machine is shallow.
  The script's total for October 6 to December 23 equals the prototype's.

## 2. Add the skill that uses it

- **Decision:** add the Archon-local skill `review-code-volume` in
  `.agents/skills/review-code-volume/SKILL.md`, with a relative symlink in
  `.claude/skills/` like `review-omarchy-update` has. It is short and only
  reads and reports. It triggers when the user asks how much code they wrote or
  generated, lines per day, or a repeat of that review. It tells the agent to:
  - run `scripts/count-lines.rb` instead of writing a new counter,
  - find the date of the previous review in `~/.claude/history.jsonl`, and
    report both the whole period and the days since that review,
  - explain spikes from the largest commits and new repositories, such as ports,
    reformatting, or moved code,
  - chart the daily numbers when a chart tool is available,
  - say what is counted, that today is partial, and that lines measure volume
    and not value.
- **Model:** Sonnet, in a chain with item 1.
- **Footprint:** `.agents/skills/review-code-volume/`,
  `.claude/skills/review-code-volume`.
- **Depends on:** 1.
- **Status:** integrated.
- **Commits:** `0836853`, `bf568ff`.
- **Times:** started 2026-12-24 19:39, integrated 2026-12-24 19:48, 9 min. Implementer 532 s for
  both items.
- **Measurements:** see item 1, which covers both items.
