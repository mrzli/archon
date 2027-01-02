# Backlog

Potential work, not yet agreed. When an item is taken up, items that change
another repository go there as a handoff.

An item with the line `Remind at session start.` is shown when a new Claude
Code chat opens in this repository, through a `SessionStart` hook in the
untracked `.claude/settings.local.json`.

## 8. Retest the NVIDIA freeze when external monitors wake (paused until about 2027-01-12)

Added 2026-12-10. Highest priority. Retest started 2026-12-30, result
checked 2027-01-02. Paused since then, because the user is away from the external
monitors and expects to have them again around 2027-01-12.

Remind at session start.

The desktop froze permanently, needing a forced reboot, when two external
monitors woke from idle after the screen had locked. No suspend was involved.
This happened three times between 2026-11-08 and 2026-11-14, not on every wake.
The trace showed the driver stuck in its DIFR prefetch code
(`nvDIFRPrefetchSurfaces`). The user reported it on
[NVIDIA open-gpu-kernel-modules#1205](https://github.com/NVIDIA/open-gpu-kernel-modules/issues/1205),
where NVIDIA's maintainer said on 2026-12-08 that the complete DIFR fix is in
driver 620.85.02 and later. The maintainer wrote "Closing for now", but the
issue was still open on 2026-12-30. The user promised there to retest and report
back.

The report says that both monitors were on the NVIDIA GPU. On 2026-12-30, only
HDMI-A-1 was, and DP-2 was on the Intel GPU. The report names the same ports, so
the setup was probably the same then.

Result from 2026-12-30 22:18 to 2027-01-02 09:08, in one boot on driver
620.85.02 and kernel 7.3.11-2-omarchy, with both monitors connected: 8 valid
wakes, no freeze, and no hung-task, DIFR, or Xid message in the kernel log. Four
of the wakes logged `HDMI FRL link training failed`, with no freeze after it.

While the displays were off, HDMI-A-1 also disconnected and reconnected about
270 times, typically 8 minutes apart. Each reconnect powered up the GPU and made
Hyprland set the display mode again, also without a freeze. These are not valid
wakes, because nobody returned to the machine.

The result is not conclusive. Three freezes in a week of use is about one every
two days, so 2.5 days without one can be luck. The November logs are gone, so the
number of wakes per freeze then is unknown. The laptop in the Omarchy report
below froze on 3 of 140 wakes.

Steps:

1. Once the monitors are back, use the machine normally with both for about 5
   more days, and let the screen lock and the displays turn off from idle. With
   the first 2.5 days, that makes about a week, as long as the period with the
   three freezes. Note the date it resumes and the driver version, which may have
   changed.
2. Count the valid wakes and look for freeze traces since it resumed. A wake is
   valid when the displays were off long enough for the GPU to power down. The
   kernel then logs `nvidia 0000:02:00.0: Enabling HDA controller` when the
   monitors wake. Count only messages that `omarchy-shell` follows with
   `idle-monitor: active` within about 4 seconds, because the HDMI-A-1
   reconnects log the same kernel message. Count only wakes with HDMI-A-1
   connected.
3. If it froze, collect the hung-task traces from the affected boot's kernel log
   (`journalctl -k -b -1` for the previous boot) and draft a report for
   NVIDIA#1205. Otherwise, draft a short note there with the driver version and
   the number of valid wakes. The user approves either text before it is posted.

The matching Omarchy report from another hybrid Intel and NVIDIA laptop,
[omarchy#18603](https://github.com/omacom/omarchy/issues/18603), was still open
on 2026-12-30.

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
