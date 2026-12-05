# Omarchy 4.6 adaptation queue

Items agreed from the review of Omarchy 4.6 (installed 4.6.0-1, newest
migration 1796379325). Branch: `omarchy-4-6`.

## 1. Install gh, Claude Code, and Codex on a fresh install

Decision: A fresh Omarchy 4.6 install no longer has `gh` (github-cli),
`claude` (claude-code), or `codex` (openai-codex). Omarchy 4.5 declared them as
mise tools; 4.6 makes them optional packages
(`/usr/share/omarchy/migrations/1795441383.sh`, `omarchy install ai cli`).

- `docs/installation.md`, "Run setup": add `omarchy pkg add github-cli` before
  `gh auth login`, so the sign-in works on a fresh install.
- `setup/setup.rb`: add `'github-cli'` to the repository package list in
  `install_packages`. Install Claude Code and Codex with
  `omarchy install ai cli claude` and `omarchy install ai cli codex`, skipping
  each, with a log line, when `omarchy install ai cli --check <agent>` exits 0.
  This must run before `install_claude_plugins` and `configure_codex`.
- Update the setup tests (`setup/tests/`) for the new commands.

Model: Haiku (contained change in setup, its tests, and one doc). Review model:
Sonnet (trial), plus Opus `review-code` as one of the first two cheapest-tier
items.

Footprint: `setup/setup.rb`, `setup/tests/setup_test.rb`,
`setup/tests/commands.rb`, `setup/tests/test_helpers.rb`,
`docs/installation.md`.

Depends on: none.

Status: integrated

Commits: bffd2eb, e727001, d5c5c91

Times: started 2026-12-05 02:50, integrated 2026-12-05 02:57 (7 min); implementer run 2 min, fix run 1 min

Measurements: Haiku; no restarts; first check run passed; Haiku-run Sonnet review: no findings; Opus review-code: 1 minor (Omarchy's installer relinks the agent instruction files before install_home_files), 1 nit (no call-order test), both missed by the Sonnet review; fix round 1 on Haiku, read by the main session; checks rerun after rebase passed. Tokens: implementer 91.7k, Opus review 58.4k.

## 2. Switch this machine to Plain as the default editor

Decision: Setup does not set the default editor, so a new install keeps
Omarchy 4.6's default, Plain. Bring existing machines in line with a one-time
script, `migrations/use-plain-editor.sh`, in the style of earlier migrations
(`#!/usr/bin/env bash`, `set -euo pipefail`, a comment saying to run it
manually once on each machine). It installs the `plain` package with
`omarchy pkg add plain` and then runs `omarchy default editor plain`, which
records the choice and points every text MIME type at the editor handler.
Both are safe to run again.

Model: Haiku (one new script). Review model: Sonnet (trial), plus Opus
`review-code` as the second of the first two cheapest-tier items.

Footprint: `migrations/use-plain-editor.sh` (new); `migrations/.gitkeep` may
stay.

Depends on: none.

Status: integrated

Commits: 3acbd6a

Times: started 2026-12-05 02:52, integrated 2026-12-05 02:54 (2 min); fork run 57 s

Measurements: fork of the main session; no restarts; first check run passed; Opus review-code: no findings; 0 fix rounds. Tokens: fork 179k, review 49.6k.

## 3. One migration script for the move to Omarchy 4.6

Decision: Rename `migrations/use-plain-editor.sh` (item 2) to
`migrations/migrate-to-omarchy-4-6.sh`, which collects every one-time step
for bringing an existing machine to the Omarchy 4.6 defaults. Later agreed
one-time steps go in this script too. Its header comment says it is run once
manually on each machine installed before Omarchy 4.6, and the editor step
keeps its own short comment.

Model: fork of the main session (a few lines, no design question).

Footprint: `migrations/use-plain-editor.sh` → `migrations/migrate-to-omarchy-4-6.sh`.

Depends on: 2.

Status: integrated

Commits: d2cc28f

Times: started 2026-12-05 02:54, integrated 2026-12-05 02:57 (3 min); fork run 1 min

Measurements: fork of the main session; no restarts; first check run passed; Opus review-code: no findings; 0 fix rounds; checks rerun after rebase passed. Tokens: fork 195k, review 45.2k.

## 4. Setup removes the Spotify and Netflix web apps

Decision: Omarchy 4.6 adds Spotify and Netflix web apps to new installs. Add
both to the web apps that `remove_unwanted_webapps` in `setup/setup.rb`
removes, next to Basecamp and HEY, and update the setup tests. This machine
has neither launcher, so no migration step is needed.

Model: fork of the main session (a few lines, no design question).

Footprint: `setup/setup.rb`, `setup/tests/`.

Depends on: 1 (same files).

Status: integrated

Commits: 7e6f17e

Times: started 2026-12-05 02:57, integrated 2026-12-05 02:59 (2 min); fork run 1 min

Measurements: fork of the main session; no restarts; first check run passed; Opus review-code: no findings; 0 fix rounds. Tokens: fork 209k, review 48.5k.

## 5. Archon's monitors.lua ignores the monitor panel's saved choices

Decision: Omarchy 4.6's display panel saves choices per monitor in
`~/.local/state/omarchy/monitors/settings`, and they win over
`~/.config/hypr/monitors.lua`. Add `omarchy_monitor_panel_settings = false`
with a one-line comment at the top of `data/home/.config/hypr/monitors.lua`,
so Archon's file alone sets every monitor (the documented switch in Omarchy's
template `config/hypr/monitors.lua`; read in
`/usr/share/omarchy/default/hypr/monitor-settings.lua`). Nothing else in the
file changes.

Model: fork of the main session (one line, no design question).

Footprint: `data/home/.config/hypr/monitors.lua`.

Depends on: none.

Status: integrated

Commits: 77f255a

Times: started 2026-12-05 03:11, integrated 2026-12-05 03:12 (1 min); fork run 33 s

Measurements: fork of the main session; no restarts; first check run passed; Opus review-code: no findings; 0 fix rounds. Tokens: fork 208k, review 50.2k.

## 6. Bring this machine's packages to a fresh 4.6 install

Decision: In `migrations/migrate-to-omarchy-4-6.sh`, add steps that make the
packages match a fresh Omarchy 4.6 install:

- Drop `chromium`, `udiskie`, `ttf-ia-writer`, `xorg-xsetroot`,
  `moonlight-qt`, and `noto-fonts-cjk` with `omarchy pkg drop`.
- Drop `sddm` only when greetd is the running display manager
  (`systemctl is-active --quiet greetd.service`); otherwise skip it with a
  message to reboot and run the script again. Omarchy's migration 1795834060
  switched the login screen to greetd but leaves SDDM running until the next
  boot.
- Add `noto-fonts-cjk-vf` (after dropping `noto-fonts-cjk`, which conflicts
  with it), `terminus-font`, `fcitx5-table-extra`, and
  `maplemono-nf-cn-basic` with `omarchy pkg add`.

Keep: `mpv` (owe requires it) and `plymouth` (omarchy-settings requires it).
All steps safe to repeat. Not run on this machine by the implementer.

Model: fork of the main session (a few lines, no open design question).

Footprint: `migrations/migrate-to-omarchy-4-6.sh`.

Depends on: 3.

Status: integrated

Commits: d00816c, e1b5611

Times: started 2026-12-05 03:13, integrated 2026-12-05 03:18 (5 min); fork run 1.2 min, fix run 1.3 min

Measurements: fork of the main session; no restarts; first check run passed; Opus review-code: 1 minor (Chromium dropped without checking the default browser), 2 nits (one-transaction drop undocumented, SDDM leftovers); fix round 1 on the fork, applied exactly as suggested; checks rerun after rebase passed. Tokens: fork 245k, review 60.4k.

## 7. Bring the installation guide and drives README in line with 4.6

Decision (listed choice: docs brought in line with current behavior):

- `docs/installation.md`: rename the "Chromium" section to "Google Chrome".
  Rewrite "Install Omarchy" for the 4.6 installer (omacom/omarchy-iso
  `configs/airootfs/root/configurator`): a welcome screen (Space starts a
  live session instead), language, keyboard layout, timezone, username,
  password twice, a review of the answers, install disk, installation mode,
  and the install confirmation. The installer no longer asks for a hostname:
  it names the machine from the username and hardware (change it under
  Setup > Network > Hostname). Every install is encrypted; drop the
  `CTRL + C` note.
- `components/archon-cli/lib/archon/commands/drives/README.md`: Omarchy's
  own automounter, not Udiskie, mounts drives when plugged in.

Model: fork of the main session (docs, context already in the session).

Footprint: `docs/installation.md`,
`components/archon-cli/lib/archon/commands/drives/README.md`.

Depends on: 1 (same doc; integrated).

Status: integrated

Commits: be03723, dc8d6e8, 2556d24

Times: started 2026-12-05 03:14, integrated 2026-12-05 03:17 (3 min); fork run 1.6 min, fix run 12 s

Measurements: fork of the main session; no restarts; first check run passed; Opus review-code: 1 minor (step 9 missed the one-disk case); fix round 1 on the fork, applied exactly as suggested. Tokens: fork 237k, review 72k.

## 8. Switch the boot image to Omarchy's 4.6 boot splash

Decision: On a machine upgraded to 4.6 with a locally changed
`/etc/mkinitcpio.conf.d/omarchy_hooks.conf`, pacman saved Omarchy's new
version as `omarchy_hooks.conf.pacnew`, so the boot image still uses
Plymouth instead of the Omarchy boot splash. In
`migrations/migrate-to-omarchy-4-6.sh`, add a step that runs only when the
`.pacnew` exists: move it over `omarchy_hooks.conf` with sudo, rebuild the
boot images with `sudo omarchy-boot-rebuild`, and print that a reboot is
needed and that the disk password prompt and login should be checked. The
local file's only extra, `resume`, comes from `omarchy_resume.conf`. The
comment advises taking a snapshot before running the script.

Model: fork of the main session (a few lines, no open design question).

Footprint: `migrations/migrate-to-omarchy-4-6.sh`.

Depends on: 6.

Status: integrated

Commits: ac2c336, 18325e0

Times: started 2026-12-05 03:24, integrated 2026-12-05 03:29 (5 min); fork run 1.5 min, fix run 1 min

Measurements: fork of the main session; no restarts; first check run passed; Opus review-code: 1 major (failed rebuild skipped on rerun), 1 minor (Zenbook A16 command line), 1 nit (resume comment); fix round 1 on the fork (session model, most capable); Opus re-review: resolved, 1 nit left (success message assumes sway, seatd and quickshell, which 4.6 base installs). Tokens: fork 271k, reviews 66k + 52k.

## 9. Leave no leftover .pacnew files, as on a fresh install

Decision: In `migrations/migrate-to-omarchy-4-6.sh`, add a step that:

- Moves the `.pacnew` copies of `/etc/sysctl.d/90-omarchy-file-watchers.conf`
  (Omarchy's; adds only a comment) and of
  `/etc/tpm2-tss/fapi-profiles/P_ECCP384SHA384.json` and
  `P_RSA3072SHA384.json` (the current tpm2-tss defaults a fresh install has;
  the installed files are unedited 4.1.3 defaults) over their files when they
  exist.
- Deletes the Arch packages' leftover copies, keeping the configured files a
  fresh install also has: `/etc/pacman.d/mirrorlist.pacnew` (would replace
  Omarchy's mirror), `/etc/locale.gen.pacnew` (would comment out
  en_US.UTF-8), `/etc/conf.d/wireless-regdom.pacnew` (would drop the HR
  region). Explicit targets, `sudo rm -f --`, absent files tolerated.

Changed after review: the TPM profiles were first deleted on the false claim
that they held the same values.

Model: fork of the main session (a few lines, no open design question).

Footprint: `migrations/migrate-to-omarchy-4-6.sh`.

Depends on: 8.

Status: integrated

Commits: 85c69e8, b01d5d1

Times: started 2026-12-05 03:29, integrated 2026-12-05 03:34 (5 min); fork run 1.2 min, fix run 1 min

Measurements: fork of the main session; no restarts; first check run passed; Opus review-code: 1 major (TPM profiles differ, a fresh install has the .pacnew versions; the decision itself was wrong), 1 minor (comment); fix round 1 on the fork (session model); Opus re-review: resolved, 1 minor (this queue note, now fixed), 1 nit. Tokens: fork 285k, reviews 54k + 51k.

## 10. Add a fresh install's app launchers

Decision: In `migrations/migrate-to-omarchy-4-6.sh`, run
`omarchy-refresh-applications`, which copies every launcher a fresh 4.6
install gets (this machine lacks Activity Monitor and Herdr; it also re-adds
Basecamp, HEY, Spotify, and Netflix). The completion message then tells the
user to run `arc setup`, which removes those four web apps again, the same
order as a fresh install followed by setup.

Model: fork of the main session (a few lines, no open design question).

Footprint: `migrations/migrate-to-omarchy-4-6.sh`.

Depends on: 9.

Status: integrated

Commits: 7937516, c26d38b

Times: started 2026-12-05 03:38, integrated 2026-12-05 03:41 (3 min); fork run 1.2 min, fix run 1 min

Measurements: fork of the main session; no restarts; first check run passed; Opus review-code: 2 nits (ChatGPT launcher overwritten, disclosed; vague completion message); fix round 1 on the fork, applied as suggested. Tokens: fork 305k, review 55k.

## 11. Setup installs clang

Decision: Omarchy no longer installs `clang`, but setup relies on it: the
Claude Code `clangd-lsp` plugin and the VS Code clangd extension need
`clangd`. Add `'clang'` to the repository package list in
`install_packages` in `setup/setup.rb`, and fix the `clangd-lsp` comment in
`install_claude_plugins`, which says clangd comes from Omarchy. Update setup
tests if they pin the package list.

Model: fork of the main session (a few lines, no open design question).

Footprint: `setup/setup.rb`, `setup/tests/`.

Depends on: none.

Status: integrated

Commits: f92a1c0

Times: started 2026-12-05 03:43, integrated 2026-12-05 03:47 (4 min); fork run 1.4 min

Measurements: fork of the main session; no restarts; first check run passed; Opus review-code (shared with the other item, 58.9k tokens): 1 nit (long comment, consistent with the file); 0 fix rounds.

## 12. Remove git-delta, Alacritty, and EasyEffects

Decision: In `migrations/migrate-to-omarchy-4-6.sh`, add `git-delta`,
`alacritty`, and `easyeffects` to the packages dropped (the user installed
or tried them and no longer uses them; a fresh 4.6 install has none of them),
and delete the leftover `~/.local/share/applications/Alacritty.desktop`
launcher (`rm -f`). The launcher refresh (item 10) copies Alacritty.desktop
only while alacritty is installed, so the drop must come before it.

Model: fork of the main session (a few lines, no open design question).

Footprint: `migrations/migrate-to-omarchy-4-6.sh`.

Depends on: 10.

Status: integrated

Commits: 865dbf1 (rebased from 4231c8e)

Times: started 2026-12-05 03:43, integrated 2026-12-05 03:47 (4 min); fork run 1.3 min; checks rerun after rebase passed

Measurements: fork of the main session; no restarts; first check run passed; Opus review-code (shared with the other item, 58.9k tokens): 1 minor (EasyEffects data left in home, goes to the leftover-files item), 1 nit (unwrapped commit body); 0 fix rounds.

## 13. Remove the Figma and GitHub web apps

Decision: An older Omarchy version created Figma and GitHub web app launchers
(`~/.local/share/applications/{Figma,GitHub}.desktop`, made on 2026-11-05
with nine other default web apps); 4.6 no longer ships them and the user does
not use them. In `migrations/migrate-to-omarchy-4-6.sh`, remove both with
`OMARCHY_REMOVE_NOTIFY=false omarchy webapp remove <name>` when the launcher
exists (as setup's `remove_unwanted_webapps` does), so absent ones are
skipped.

Model: fork of the main session (a few lines, no open design question).

Footprint: `migrations/migrate-to-omarchy-4-6.sh`.

Depends on: 12.

Status: integrated

Commits: e346afc

Times: started 2026-12-05 03:47, integrated 2026-12-05 03:49 (2 min); fork run 1.2 min

Measurements: fork of the main session; no restarts; first check run passed; Opus review-code: 1 nit (top-level launcher check only, unlike setup's recursive one; left as requested); 0 fix rounds. Tokens: fork 323k, review 50k.

## 14. Remove lazydocker and five small tools

Decision: In `migrations/migrate-to-omarchy-4-6.sh`, add `lazydocker`,
`wget`, `bc`, `dmidecode`, `xmlstarlet`, and `libqalculate` to the
packages dropped (no sign of use; a fresh 4.6 install has none of them and
no Omarchy 4.6 tool calls them; nothing requires them), and delete the
leftover `~/.local/share/applications/Docker.desktop` launcher, which runs
lazydocker (`rm -f`). Home data they leave (`~/.config/qalculate`,
`~/.local/share/qalculate`) goes to the leftover-files item.

Model: fork of the main session (a few lines, no open design question).

Footprint: `migrations/migrate-to-omarchy-4-6.sh`.

Depends on: 13.

Status: integrated

Commits: 61a5909, ebda4b2

Times: started 2026-12-05 03:53, integrated 2026-12-05 03:57 (4 min); fork run 1.2 min, fix run 1 min

Measurements: fork of the main session; no restarts; first check run passed; Opus review-code: 1 minor (comments said Omarchy 4.6 dropped its Docker launcher; it still ships optional support); fix round 1 on the fork, as worded. Tokens: fork 347k, review 56k.

## 15. Delete leftover home files a fresh install lacks

Decision: In `migrations/migrate-to-omarchy-4-6.sh`, after the package and
launcher steps, delete with explicit targets (`rm -rf --`, absent ones
tolerated):

- Settings of removed programs: `~/.config/{imv,nautilus,easyeffects,qalculate,Signal,xournalpp}`,
  `~/.local/share/{nautilus,nautilus-python,sddm,easyeffects,qalculate}`.
- Backups from the Omarchy 4.0 upgrade: names matching
  `*.omarchy-upgrade-to-quattro.*` directly in `~/.config`,
  `~/.config/hypr`, `~/.local/share`, and `~/.local/share/applications`.
- `~/.local/state/omarchy/monitors/scaling` (an old log).
- `~/.local/share/applications/icons/ChatGPT.png` (unused once the launcher
  refresh gives ChatGPT Omarchy's icon).
- The Chromium profile, only when the `chromium` package is gone (its
  removal is conditional) and only after the user confirms at a prompt that
  Chrome has everything needed: replace `~/.config/chromium` with just the
  file a fresh install has, a copy of
  `/usr/share/omarchy/config/chromium/Default/Preferences`. Skipped when the
  user declines or when only that file is left.

Model: fork of the main session (a few lines, no open design question).

Footprint: `migrations/migrate-to-omarchy-4-6.sh`.

Depends on: 14.

Status: integrated

Commits: f8d0a5f, 56e809a, 8e139b6

Times: started 2026-12-05 03:57, integrated 2026-12-05 04:07 (10 min); fork run 1.6 min, fix runs 1.8 + 1.1 min

Measurements: fork of the main session; no restarts; first check run passed; Opus review-code: 1 major (fresh install keeps NativeMessagingHosts), 3 minor (missing source, missing find directory, prompt without terminal), 1 scope (more 4.0 backups), 1 nit; fix round 1 on the fork (session model); Opus re-review: resolved, 2 minor (unreadable directories, running Chromium); fix round 2 applied exactly. Tokens: fork 76k after resume, reviews 74k + 68k.

## 16. Remind the user to switch to systemd-boot

Decision: A fresh 4.6 install boots with systemd-boot; existing installs stay
on Limine until the user switches under Update > Secure Bootloader (an
interactive trial boot that rolls back on failure). Extend the final message
of `migrations/migrate-to-omarchy-4-6.sh`: after rebooting and checking the
new boot screen, switch the boot loader with Omarchy menu > Update > Secure
Bootloader. Not automated in the script.

Model: fork of the main session (one message).

Footprint: `migrations/migrate-to-omarchy-4-6.sh`.

Depends on: 15.

Status: integrated

Commits: 0ca83bc, 4f3ca32

Times: started 2026-12-05 04:07, integrated 2026-12-05 04:12 (5 min); fork run 1.6 min, fix run 1 min

Measurements: fork of the main session; no restarts; first check run passed; Opus review-code: 3 minor (snapshot loss not warned, fallback wording, rerun step missing), 1 nit (duplicate reboot line); fix round 1 on the fork, applied exactly. Implementer found no 'Update > Secure Bootloader' entry and named omarchy-boot-switch instead (review confirmed). Tokens: fork 77k, review 67k.

## 17. Adopt Omarchy's shared agent instructions file

Decision: Omarchy 4.6 keeps one personal instructions file,
`~/.agents/AGENTS.md`, and `omarchy agent instructions` links each agent's
global file to it (`~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, Pi's, and
others). Archon adopts it:

1. `git mv data/home/.codex/AGENTS.md data/home/.agents/AGENTS.md`. Content
   unchanged except references to the old path.
2. Delete `data/home/.claude/CLAUDE.md` (the one-line `@~/.codex/AGENTS.md`
   pointer).
3. Setup: after `install_home_files` has copied `~/.agents/AGENTS.md`, run
   `omarchy agent instructions` with no harness names, so it links every agent
   whose config directory exists, as Omarchy does itself. It is idempotent (a
   target already linked is skipped). Add tests in `setup/tests/` for the call
   and its order.
4. Remove the setup comment above `install_ai_clis` about Omarchy's installer
   replacing those files; the order constraint it describes is gone. Keep the
   test of the call order only if another reason remains; otherwise drop it.
5. Update every reference to the old path in the repository: the global rules'
   sentence naming `~/.codex/AGENTS.md` as an Archon-managed file (now
   `~/.agents/AGENTS.md`), the README link, `data/AGENTS.md`'s "Global Agent
   Instructions" rule, docs, and tests. Search the whole repository.
6. `migrations/migrate-to-omarchy-4-6.sh`: delete `~/.claude/CLAUDE.md` and
   `~/.codex/AGENTS.md` when each is a regular file, not a link (Archon's old
   copies), so Omarchy's linking replaces them cleanly instead of keeping them
   as `.bak` files. Links are left alone, so the step is safe to repeat. Say in
   a comment that `arc setup`, which the final message already asks for,
   installs the shared file and links them.

Model: Sonnet (several units, decision fully specified). Review: Opus.

Footprint: `data/home/.codex/AGENTS.md` -> `data/home/.agents/AGENTS.md`,
`data/home/.claude/CLAUDE.md`, `setup/setup.rb`, `setup/tests/`,
`README.md`, `data/AGENTS.md`, `docs/`, `migrations/migrate-to-omarchy-4-6.sh`.

Depends on: 16.

Status: integrated

Commits: ae25f25, 3b9c4f6, 7c02afc, 8271887

Times: started 2026-12-05 04:14, integrated 2026-12-05 04:22 (8 min); implementer run 4.8 min, fix run 0.9 min

Measurements: Sonnet; no restarts; first check run reported green but the implementer had skimmed it and a test failed; its own Opus review: 1 blocking (repeat-run test counted one call over two runs), 1 minor, 1 nit, fixed by the Sonnet implementer; Opus re-review of the blocking fix: resolved, 1 minor (run 2 not really checked), 1 nit; fix round 2 applied exactly. Tokens: implementer 77k, re-review 52k.

## 18. Record the Omarchy 4.6 review

Decision: In `docs/omarchy-review.md`, set the reviewed version to 4.6.0-1
and the newest reviewed migration to 1796379325. Replace the paragraph about
the 4.5 review's coverage with one saying the review of 4.6 covered every
migration in the range (each got a status). Documentation only; check
`git diff --check`.

Model: fork of the main session (two lines).

Footprint: `docs/omarchy-review.md`.

Depends on: 17 (both on the same branch; no overlap, but kept in order).

Status: integrated

Commits: 8d9b343 and the nit fix after it

Times: started 2026-12-05 04:22, integrated 2026-12-05 04:23 (1 min); fork run 0.4 min

Measurements: fork of the main session; no restarts; first check run passed; Opus review-code: 1 nit (range start unstated), applied exactly by the main session. Tokens: fork 163k, review 46k.

## 19. Fix VS Code windows left on the temporary workspace

Decision (repair from fix-bug; the user asked for the fix):

- Symptom: `arc w vsc start` opens the windows on the temporary workspace
  `name:archon-vsc-<pid>` and groups them, but leaves the group there instead
  of moving it to the chosen slot. No error is printed. Reproduced twice on
  2026-12-05 after the Omarchy 4.6 update (Hyprland 0.56.2 -> 0.57.2).
- Cause (confirmed): Hyprland 0.57 no longer reports an `id` for a named
  workspace. `hyprctl -j clients` gives a window on a named workspace
  `"workspace": {"address": "archon-vsc-test", "type": "normal", "name":
  "archon-vsc-test"}`, and `hyprctl -j workspaces` lists it with `"id": null`.
  `window_workspace_id` (`visual_studio_code/hyprland.rb`, `dig('workspace',
  'id')`) returns nil, and `move_windows_to_slot` treats nil as "window
  closed during the launch" (`next if current.nil?`), so it skips every
  window silently. `workspace_selector` (`fetch('id')`) would raise KeyError
  when extending a group that sits on a named workspace.
- Reproduction: move a VS Code window group to `name:archon-vsc-test`, then
  call `Archon::VisualStudioCode.move_windows_to_slot(run, [address], 2)` with
  `Shared.run_process`: it returns without dispatching anything and the windows
  stay. Calling `o.workspaces.move_window(2, false)` after focusing the window
  moves the group correctly, so Omarchy's helper is fine.
- Expected: the group ends on the chosen slot of the focused monitor; a window
  that really closed is still skipped; a move that fails raises.
- Repair: tell "window gone" apart from "window on a workspace without a
  numeric id". Compare workspaces by something every workspace has, as the
  Hyprland docs for the clients/workspaces JSON allow (check what Hyprland
  0.57 documents; rely only on documented fields, or report if none fits).
  Fix `workspace_selector` the same way. Search the workspace code for other
  reads of a workspace `id` that assume it is always present.
- Regression coverage: unit tests with client JSON in Hyprland 0.57's shape
  (named workspace without `id`), failing before the fix. Run the required
  checks: `bash tests/test.sh` and
  `bash components/archon-cli/tests/run-integration.sh`.
- Do not move or close the user's live windows.

Model: Opus (bug; reading Hyprland's documented JSON fields is a design detail).

Footprint: `components/archon-cli/lib/archon/commands/workspaces/visual_studio_code/`
and its tests.

Depends on: none (no overlap with 17 or 18), but integrates after 17.

Status: integrated

Commits: 7d3dda6, 3cfff1e, e55fc65, ec31092, c584612 (after rebase)

Times: started 2026-12-05 04:20, integrated 2026-12-05 04:39 (19 min); implementer run 9.7 min, fix runs 1.5 + 1.5 + 1.6 min

Measurements: Opus; no restarts; first check run passed; run-integration.sh has 1 failure that also fails on the base (queued separately as B2); its own Opus review: 2 minor, 1 nit; main-session decisions on 3 questions; Opus review of the selector change: 1 major (claimed bare names are undocumented; wrong: the wiki lists bare names and not name:), 1 minor, 1 nit; fix round 3 switched to bare names after a doc check and a live check; final Opus review: no blocking or major, 1 minor (names that look like selectors, e.g. previous, are misread; no documented fix), 3 nits, left open. Tokens: implementer 139k, reviews 56k + 55k.
