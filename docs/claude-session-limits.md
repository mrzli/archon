# Claude Code session limits

Each interactive Claude Code session may use at most 24 GB of memory, together
with its subagents and their commands. All sessions together may use at most 65%
of the installed memory, and share one lower processor priority. This holds back
a runaway command or many busy agents.

## How it works

`~/.local/bin/claude` is a script that starts the next `claude` in `PATH`.
Omarchy's account dispatcher, which switches between subscription accounts,
comes earlier in `PATH` and runs this script.

- With a terminal on both standard input and standard output, the script starts
  Claude Code in a systemd scope of its own, a group of processes that systemd
  can limit. The scope is in `app-claude.slice`, the group of all sessions.
- Without one, such as `claude -p` run by an agent, it starts Claude Code
  directly. A command that a session runs then stays within that session's
  limit.
- When it cannot reach the user's systemd manager, it prints a warning and
  starts Claude Code without limits.

`arc agents restart` starts a session again as `claude`, so that the new process
goes through the dispatcher and the script.

## Memory

A scope may use 24 GB of memory and 2 GB of swap. At the limit, the kernel ends
the largest process in the scope, such as a runaway test. The other processes
keep running (`OOMPolicy=continue`). Ending the whole scope would let one test
end the session.

The swap limit keeps one session from filling the swap that all programs share.
Some swap stays allowed, so that the memory of an idle session can be moved out.

All sessions together may use 65% of the installed memory, about 40 GB on a
64 GB machine, so that other programs keep about a third. At that total, the
kernel ends the largest process in any session. Omarchy's own cap on desktop
apps is separate and does not cover the sessions. The two caps add up to more
than the installed memory, so memory can still run out when both are used.

## Processor

`app-claude.slice` has a processor weight of 20, while the default is 100. The
weight counts only while programs compete for the processor. Sessions then run
more slowly but keep a share, and nothing is ended. While the processor is free,
they can use all of it. Several busy sessions share this one low priority.

The slice sits directly under `app.slice`, beside Chrome, Chromium, and VS Code,
so sessions give way to them. Inside `app-graphical.slice`, where Omarchy runs
desktop apps, the sessions would get no lower priority than these programs.

A cap such as `CPUQuota` would slow agents down while the processor is free.

## Risks

- When the memory goes to many small processes, the largest one may be Claude
  Code itself. The kernel then ends the session, and its remaining commands may
  keep running within the limit. `claude --continue` brings the conversation
  back.
- Under long memory pressure, systemd-oomd may end a whole session, not only its
  largest process.
- A command with a time limit may exceed it while other programs keep the
  processor busy.
- `omarchy install ai cli claude` takes the script for an installed Claude Code,
  so it does not install a removed `claude-code` package again. Setup does, as
  does `omarchy pkg add claude-code`. Neither brings back the app launcher entry
  for Claude Code that `omarchy remove ai cli claude` deletes.
- Claude Code's own installer also uses `~/.local/bin/claude`. Omarchy installs
  the `claude-code` package instead, which turns self-updates off.
- Chromium moves itself into a scope of its own, and containers belong to the
  `docker.service` of rootless Docker. Neither limit covers the headless
  browsers of tests or the containers that an agent starts.
