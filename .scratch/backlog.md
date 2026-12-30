# Backlog

Potential work, not yet agreed. When an item is taken up, items that change
another repository go there as a handoff.

An item with the line `Remind at session start.` is shown when a new Claude
Code chat opens in this repository, through a `SessionStart` hook in the
untracked `.claude/settings.local.json`.

## 8. Retest the NVIDIA freeze when external monitors wake

Added 2026-12-10. Highest priority.

Remind at session start.

The desktop froze permanently, needing a forced reboot, when two external
monitors on the NVIDIA GPU woke from idle after the screen had locked. No
suspend was involved. The trace showed the driver stuck in its DIFR prefetch
code (`nvDIFRPrefetchSurfaces`). The user reported it on
[NVIDIA open-gpu-kernel-modules#1205](https://github.com/NVIDIA/open-gpu-kernel-modules/issues/1205),
where NVIDIA's maintainer said on 2026-12-08 that the complete DIFR fix is in
driver 620.85.02 and later, and closed the issue. The user promised there to
retest and report back.

Omarchy 4.6.1 ships 620.85.02 (`linux-omarchy-nvidia-open 1:7.3.6-17`). The
update is installed and waits for a restart.

Steps:

1. Restart, then confirm that `pacman -Q linux-omarchy-nvidia-open` shows
   `1:7.3.6-17` or later and that `cat /sys/module/nvidia/version` shows
   620.85.02 or later.
2. Connect both external monitors and let the screen lock and the displays turn
   off from idle several times.
3. If it freezes again, collect the hung-task traces from the previous boot's
   kernel log (`sudo journalctl -k -b -1`) and report on NVIDIA#1205.
   Otherwise, post a short note there that 620.85.02 fixed it.

The matching Omarchy report from another hybrid Intel and NVIDIA laptop,
[omarchy#18603](https://github.com/omacom/omarchy/issues/18603), is still open.

## 1. Protection against package supply-chain attacks

Added 2026-10-30. Prompted by the September 2025 npm attacks (the hijacked
`chalk` and `debug` releases and the Shai-Hulud worm), where malicious versions
were installed within hours of publication and ran through install scripts.

Options discussed:

- Release-age cooldown (recommended): package managers refuse versions younger
  than a set age, such as one day. Declarative, so it fits `data/home/`. npm
  `min-release-age` in `~/.npmrc` (npm 11.10+), pnpm `minimumReleaseAge`
  (minutes; one day by default in pnpm 11), Bun `minimumReleaseAge` in
  `bunfig.toml` (seconds), Yarn `npmMinimalAgeGate`.
- Block install scripts by default (recommended): npm `ignore-scripts=true`;
  pnpm already blocks them unless allowed. Packages with native builds then
  need an explicit allow.
- Socket Firewall (`sfw`): a free wrapper that blocks packages Socket has
  confirmed malicious. Not open source, collects anonymous telemetry, and
  proxies installs; it adds little over a cooldown.
- Keep publish and access tokens out of plain files and environment variables,
  which Shai-Hulud stole to spread.

Open points:

- Find which package managers and versions are in use, to choose the settings.
- The versions and units above come from blogs and vendor pages; verify them
  against each tool's documentation before relying on them.

## 4. Review installed applications periodically

Added 2026-11-05. From time to time, check for applications the user may not
need, and add the unwanted ones to setup's removal list. Sizes below are for
each package alone, on Omarchy 4.5. These applications cost disk space only
while they are not open.

Candidates that Omarchy installs and that were kept for now:

- LibreOffice, office suite, 423 MiB.
- Pinta, image editor, which depends on the .NET runtime, 74 MiB.
- LocalSend, file sharing between nearby devices, 67 MiB.
- Cliamp, terminal music player, 39 MiB.

## 6. Intermittent Herdr restart integration test

Added 2026-11-06. The test "real Herdr restart from inside a pane reattaches
the terminal that started the workspaces", in
`components/archon-cli/tests/integration/herdr_test.rb`, sometimes fails with
"execution expired". It passed two of three runs on `master` and two of three
on the branch that reduced workspaces to a shell and an AI tool, so that change
is not the likely cause. The `master` failure was the wait for the terminal
process to exit, at `tests/workspace_helpers.rb:31`, which allows 10 seconds.

Open points:

- Find out whether the test or `arc w h restart` is at fault, because a slow or
  missed reattach would also affect real restarts.
- `bash tests/test.sh` does not run the integration tests, so this failure shows
  only when they are run by hand.

## 7. VS Code group left after a failed tab addition

Added 2026-11-29, a nit left open by the review of the VS Code part of the
workspace `start` that adds and closes projects. When `arc w vsc start` adds
tabs to a single tracked window and adding them fails, that window stays a
one-window tabbed group instead of going back to a plain window.

## 9. Restore the kernel Bugzilla API key on a reinstalled computer

Added 2026-12-11. Low priority. Prompted by filing the Wi-Fi freeze as
[kernel bug 222412](https://bugzilla.kernel.org/show_bug.cgi?id=222412).

An agent needs the user's API key to post on bugzilla.kernel.org. The key is
only in `~/.config/bugzilla/kernel-api-key`, which a reinstall erases. The user
may not need it again. If it is lost, a new one can be created in the Bugzilla
account's preferences, so this only saves a few minutes.

Proposed approach: use the existing secrets store
(`arc projects secrets init`), and keep the value in Bitwarden. The key itself
must never be committed.

1. The user saves the key in Bitwarden.
2. Add `KERNEL_BUGZILLA_API_KEY` to `NAMES` in
   `components/archon-cli/lib/archon/commands/projects/secrets/secrets.rb`.
   Update the name list in the `README.md` beside it and the expectations in
   `components/archon-cli/tests/secrets_test.rb`, then run
   `bash tests/test.sh`.
3. The user runs `arc setup` and `arc projects secrets init`, which adds the
   empty entry. The user then pastes the key into
   `~/.local/share/archon/secrets/secrets.env`.
4. Delete `~/.config/bugzilla/kernel-api-key`.

After a reinstall, the "Set up secrets" section of `docs/installation.md`
already covers this key, because the user fills in every listed secret from
Bitwarden. No project's `.env.template` should use this name. To post, an agent
reads the value from the store and sends it in the `X-BUGZILLA-API-KEY` header
to `https://bugzilla.kernel.org/rest`.

## 10. A command that moves a project: `arc projects move`

Added 2026-12-21. Low priority: build it when a project next has to be renamed
or moved. Prompted by renaming `project-tooling` to `project-template` by hand
on 2026-12-19. The command was first planned for `project-template`. In that
repository's session, the user preferred Archon as its place and "move" as its
name. It works on any repository under `~/projects/personal/<owner>/<name>` and
needs nothing from the template.

Proposed form: `arc projects move <owner>/<name> <new-owner>/<new-name>`. The
name, the owner, or both may change. The command:

1. Changes the repository on GitHub: a rename, or a transfer for a new owner.
   It asks for confirmation before a transfer.
2. Moves the folder and updates the remote.
3. Optionally copies Claude Code's session history to the new path's folder,
   `~/.claude/projects/<encoded path>`.
4. Lists the mentions of the old name and address in all the user's
   repositories.

It can't run while a session is open in the folder. An agent then fixes the
mentions, including those in the moved project, and runs each changed project's
checks.

`bin/dev libs rename` in `~/projects/personal/mrzli-jslib/.meta` is a model for
the mechanical part (`tools/src/rename.ts` and `tools/src/repo.ts`).

Open points:

- Check GitHub's transfer rules in its documentation: the rights needed,
  whether the other side must accept, and redirects. So far they were described
  only from memory.
- Copying the session history relies on undocumented Claude Code behavior. It
  worked once by hand: the old sessions were listed in the new folder. Get the
  user's approval before code relies on it.

## 12. The limits of Claude Code sessions for Codex

Added 2026-12-29. The user chose to leave it for later, and has no Codex
subscription now, so a real session can't be tried.

Give each Codex session the memory limit and the processor priority that Claude
Code sessions get, as
[Claude Code session limits](../docs/claude-session-limits.md) describes.
`/usr/bin/codex` is a script that starts the program by its full path, as
`/usr/bin/claude` is, and Omarchy's account dispatcher covers both, so the same
approach should work.

## 15. Run checks on another computer

Added 2026-12-29. An idea, not decided. The user wants to see first whether the
laptop is fast enough, now that its power limit is raised
([The laptop's processor power limit](../docs/laptop-power-limit.md)).

Agents on the laptop would send their heavy checks, such as `bin/dev verify` in
`nereus`, to the desktop, and get the output and the result back. The desktop has
a Ryzen 9 7950X and 64 GB of memory. The laptop reaches it with `ssh desktop`.

How it could work: the agent commits in its worktree and runs something like
`bin/dev verify --remote`. Git sends that commit over SSH to a folder on the
desktop that is only for checks, which runs the check there. The user's own
checkouts on the desktop stay untouched. When the desktop is off, the check runs
on the laptop.

What makes it hard:

- `nereus` uses the `mrzli-jslib` libraries from their source folders, so the
  matching versions must be sent too.
- Several agents must be able to use it at once, each with its own folder.
- Both computers need the same tool versions.
- `bin/dev` comes from `mrzli/project-template`, so the change belongs there.

First step: time `bin/dev check` on both computers, one alone and five at once,
in temporary clones. The laptop took 12 seconds alone and 53 seconds with five on
2026-12-29. The gain may be small: in the move of `nereus` to React, waiting for
checks took about a quarter of the agents' time, before the power limit was
raised.

Without building anything, whole Claude Code sessions can already run on the
desktop, over `ssh desktop` or with `herdr --remote desktop`.

## 16. Keep the laptop's 35 W limit when it starts on battery

Added 2026-12-30. Found by checking the limits after two restarts, before
running setup.

- Started plugged in: right, 90 W for long load and 120 W for short bursts.
- Started on battery: 45 W for long load instead of 35 W. The 60 W for short
  bursts was right, so the battery rule had run, and something most likely
  raised the long load limit afterward.

The laptop only uses more battery than intended under long load. Until this is
fixed, [the documentation](../docs/laptop-power-limit.md) is wrong to say that
the limits are set at every start.

The cause is `nvidia-powerd`, NVIDIA's Dynamic Boost service, which shifts power
between the processor and the GPU and which Omarchy enables. On battery,
restarting it changed 35 W to 45 W within 5 seconds. At startup it starts after
the rules have run. Applying the rule again brought back 35 W, which stayed for
the 2.5 minutes watched.

Not known:

- Whether it changes the limit again under GPU load.
- Whether switching the power profile also changes the limit. Doing so left
  45 W as it was, but was not tried from 35 W.

Options, not decided:

- Apply the rule again each time `nvidia-powerd` starts, through a systemd
  drop-in. The service does not signal when it has set the limit, so the
  drop-in has to wait for the change or a short time.
- Disable `nvidia-powerd`, which gives up Dynamic Boost.
- Accept 45 W after a start on battery and correct the documentation.
