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
