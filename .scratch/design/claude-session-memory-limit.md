# A memory limit and a processor priority for Claude Code sessions

Agreed on 2026-12-29. The memory limit is
24 GB for each interactive session, with all its subagents and their commands
together. All sessions share one lower processor priority. Item 3 of
`.scratch/delivery/memory-limits.md` builds it.

## Design

A small Bash script, `data/home/.local/bin/claude`, starts the next `claude` in
`PATH`. `~/.local/bin` comes before `/usr/bin`, so Omarchy's account dispatcher
finds the script first and runs it.

- With a terminal on standard input and output, the script starts Claude Code
  through `systemd-run --user --scope --collect --slice=app-claude.slice
  --expand-environment=no`, with `MemoryMax=24G`, `MemorySwapMax=2G`, and
  `OOMPolicy=continue`.
- Without a terminal, such as `claude -p` run by an agent or `claude plugin` run
  by setup, it starts Claude Code directly. A command that an agent runs then
  stays within that agent's session limit.
- When the user's systemd manager cannot be reached, it prints a warning and
  starts Claude Code without a limit.

`arc agents restart` starts a session again with the first word of the
old process's command line, `/usr/lib/claude-code/claude`. That skips the
script, and already skips Omarchy's account dispatcher. It will use `claude`
instead.

A unit file, `data/home/.config/systemd/user/app-claude.slice`, sets
`CPUWeight=20` for the group that holds all session scopes. The default is 100.
The weight counts only while programs compete for the processor. Sessions then
run more slowly, but always get a share, and nothing is ended. While the
processor has free threads, sessions use all of them. Being one group, several
busy sessions share one low priority.

## Evidence

Tried with small limits on systemd 262:

- `OOMPolicy=continue`: the kernel ended the process that used the memory. Its
  parent and a sibling kept running. With `stop` and `kill`, everything in the
  scope ended.
- `systemd-run --scope` keeps the process ID, so the shell and the restart
  command see the same process as before.
- The dispatcher runs a `claude` that comes earlier in `PATH` than `/usr/bin`.
- With `CPUWeight=20` against the default on one thread, the process with the
  lower weight got 0.86 s of 4 s and the other 3.37 s. Alone, it got 3.98 s.
- Starting a scope takes about 20 ms.

## Rejected

- A shell function in `~/.config/archon/bashrc`: misses starts that do not go
  through an interactive shell, such as Omarchy's application launcher.
- Changing only the places where Archon starts Claude Code: misses a typed
  `claude`.
- `OOMPolicy=stop`: one runaway test would end the whole session.
- No swap limit: a runaway session could fill the 8 GB of swap that all programs
  share. No swap at all: idle sessions could not be moved out of memory.

- `CPUQuota=2000%` for each session: slows agents down while the processor is
  free, and two busy sessions can still fill it.

## Risks

- When the memory goes to many small processes, the largest process may be Claude
  Code itself. The kernel then ends the session, and its remaining commands may
  keep running within the limit. `claude --continue` brings the conversation
  back.
- Claude Code's own installer also uses `~/.local/bin/claude`. Omarchy installs
  the `claude-code` package instead, which turns self-updates off.
- Chromium moves itself into a scope of its own, so neither limit covers the
  headless browsers of tests.
