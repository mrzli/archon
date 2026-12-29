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

## 11. A CPU limit for each Claude Code session

Added 2026-12-29, from a handoff by a session in the `nereus` project. The user
wants it later and has not agreed to build it yet.

Several agents that run tests and checks at once often take the whole
processor. Let each Claude Code session, with all its subagents and their
commands together, use at most 20 of the laptop's 24 processor threads. Four
threads then stay free for other programs. A session at the limit only slows
down, and nothing is ended.

Depends on the memory limit of 24 GB for each session, which the user agreed to
on 2026-12-29 and which is not built yet. It starts each session in a systemd
scope of its own. The CPU limit is one more property of that scope,
`CPUQuota=2000%`, where 100% is one thread.

Open points:

- Whether 20 is a fixed number or follows from the machine's threads, since
  other machines may have fewer.
- Whether a lower priority, `CPUWeight`, is better than the limit or should be
  added to it. With a lower priority, agents use the whole processor while it
  is free and give way when other programs need it. The limit also slows them
  down while the user is away. The user named the limit of 20.
- Two sessions that work hard at once can still fill the processor, since each
  has its own limit. A systemd slice that all sessions share would limit them
  together.
- Chromium moves itself into a scope of its own, so the headless browsers that
  tests start do not count toward the limit.

## 12. The limits of Claude Code sessions for Codex

Added 2026-12-29. The user chose to leave it for later, and has no Codex
subscription now, so a real session can't be tried.

Give each Codex session the memory limit and the processor priority that Claude
Code sessions get. Their design is in
`.scratch/design/claude-session-memory-limit.md` until it is built.
`/usr/bin/codex` is a script that starts the program by its full path, as
`/usr/bin/claude` is, and Omarchy's account dispatcher covers both, so the same
approach should work.

## 13. Measure the performance power profile against balanced

Added 2026-12-29. Low priority. The user agreed to it in principle, for a time
when the laptop is free. Prompted by a handoff from a session in the `nereus`
project, which asked whether the laptop is fast enough for many agents.

The laptop (Lenovo Legion Pro 7, Intel Core Ultra 9 275HX) has used
`performance` on mains power since 2026-12-29, and `balanced` on battery.
Nobody has measured what `performance` gains. The result shows whether it is
worth the louder fans.

Needs: mains power, no agents running in any project, and the user not using
the laptop. The user says when.

Steps:

1. Clone `~/projects/personal/mrzli/nereus` into a temporary folder outside the
   projects folder, and set it up there. Do not touch the user's checkout.
2. Time `bin/dev verify` in the clone, once alone and once with five copies at
   the same time, each in a clone of its own. Check first that copies can run at
   the same time, such as that they use no fixed port.
3. Do three runs for each profile in both situations. Alternate the profiles,
   and let the laptop cool down before each run. Switch with
   `powerprofilesctl set <profile>`, which leaves Omarchy's saved choice alone.
4. During each run, record the processor speed, the temperature (`coretemp`),
   and the fan speeds (`lenovo_wmi_other`).
5. Set the profile back to `performance`, delete the clones, and report a table.
