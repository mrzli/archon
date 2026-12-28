# Dictation shortcuts queue

Branch: `dictation-shortcuts`, from `938bd7a`.

## 1. Dictation cancel, clipboard, and recovery shortcuts

Status: integrated on the branch. The user confirmed on 2026-12-28 that Alt+C works,
and that left Alt+C still opens fzf in the terminal.

Commits: `ddacb3c`, `b34df20`, `caf6b4b`.

Decision, agreed by the user on 2026-12-28:

- Setup's Voxtype settings turn on `history.enabled` and leave
  `history.retention_days` at its default of 30.
- `ALT + Escape` runs `voxtype record cancel`. It is always active, so it also
  cancels a transcription just after Right Alt is released.
- `ALT + C` runs `voxtype record stop --clipboard`, only while Right Alt is held
  to dictate. Otherwise Alt+C must reach applications, because fzf uses it in
  the terminal. It does not cover a dictation started with Alt+Space.
- `CTRL + ALT + V` runs `voxtype paste-last`.
- All three exist only when Omarchy's `o.dictation_installed()` is true, and have
  descriptions, so Omarchy's keybindings menu (Super+K) lists them.
- Releasing Right Alt after Alt+Escape or Alt+C must not type anything or
  switch a clipboard dictation back to typing.
- Out of scope: `output.return_to_start_window`, and blocking Claude Code's
  question dialogs.

Footprint: `setup/setup.rb`, `setup/tests/`,
`data/home/.config/hypr/bindings.lua`, and docs this makes inaccurate.

Depends on: nothing.

Model: most capable tier, because how Alt+C is switched on and off with
Omarchy's hold binding is an open design question.

Times: started 2026-12-28 13:18, integrated 2026-12-28 13:27, 9 minutes. The implementer
ran for 8 minutes.

Measurements: Opus 5.6 implementer; no restarts or takeovers; review found 1
blocking and 2 nits, 1 fix round on the same model; first run of the required
checks passed; 213,789 tokens.

## 2. Repair Alt+C, which never copies the dictation

Status: integrated on the branch. The user confirmed on 2026-12-28 that Alt+C works,
and that left Alt+C still opens fzf in the terminal.

Commits: `033c109`.

Decision: the user reported on 2026-12-28 that Right Alt+C does nothing while
Right Alt+Escape works.

- Cause: the command passed to `hl.exec_cmd` starts with `[ "$(voxtype status)"`.
  Hyprland 0.57.2 reads a leading `[...]` as window rules
  (`spawnWithRules` in `Executor.cpp`) and removes it. The shell then gets
  `&& voxtype record stop --clipboard`, which is a syntax error.
- Expected: Alt+C while Right Alt is held stops the recording and copies the
  text, and does nothing when nothing is recording.
- Repair: write the check with `test` instead of `[`, and say why in the comment.
- Reproduction: `sh -c ' && echo ran'` fails with a syntax error, and Voxtype's
  history shows every dictation that was not cancelled as typed.

Footprint: `data/home/.config/hypr/bindings.lua`.

Depends on: item 1.

Model: a fork of the main session, because it is a one-line change.

Times: started 2026-12-28 13:31, integrated 2026-12-28 13:34, 3 minutes. The implementer
ran for 1.4 minutes.

Measurements: Opus 5.6 fork; no restarts or takeovers; review on Opus 5.6 found
nothing; first run of the required checks passed; 166,879 tokens.

## 3. Mark Archon's shortcuts in the keybindings menu

Status: integrated on the branch.

Commits: `87ce92a`, `11d66e2`. The second applies the review's nit as
suggested, approved by the user on 2026-12-28: the Alt+C description is
`Archon: Copy dictation (Right Alt)`, because the menu cut off the longer one.

Decision, agreed by the user on 2026-12-28: every description in
`data/home/.config/hypr/bindings.lua` starts with `Archon: `, such as
`Archon: Cancel dictation`, so typing "archon" in Omarchy's keybindings menu
(Super+K) shows only Archon's shortcuts. The rest of each description stays the
same. A comment at the top of the file states the pattern for later shortcuts.

Footprint: `data/home/.config/hypr/bindings.lua`.

Depends on: item 2.

Model: a fork of the main session, because it is a small text change.

Times: started 2026-12-28 13:42, integrated 2026-12-28 13:45, 3 minutes. The implementer
ran for 1.3 minutes.

Measurements: Opus 5.6 fork; no restarts or takeovers; review on Opus 5.6 found
one nit, left open; first run of the required checks passed; 177,180 tokens.

## 4. Record the rule for the user's own shortcuts

Status: integrated on the branch.

Commits: `16fa2f1`.

Decision, requested by the user on 2026-12-28: `data/AGENTS.md` gets a section
on Hyprland shortcuts, so that the user's own shortcuts stay findable in
Omarchy's keybindings menu (Super+K). It says:

- Every shortcut in `home/.config/hypr/bindings.lua` has a description that
  starts with `Archon: ` and says what the shortcut does, because the menu shows
  that text and typing "archon" there lists only these shortcuts.
- When a shortcut is added or changed, its description is added or updated in
  the same change. Removing the binding removes it from the menu, so there is
  no separate list to maintain.

Footprint: `data/AGENTS.md`.

Depends on: nothing. It describes the pattern item 3 introduces, and touches no
file of item 3.

Model: a fork of the main session, because it is a few lines in one file.

Times: started 2026-12-28 13:42, integrated 2026-12-28 13:45, 3 minutes. The implementer
ran for 0.2 minutes.

Measurements: Opus 5.6 fork; no restarts or takeovers; review on Opus 5.6 found
nothing; first run of the required checks passed; 177,031 tokens.
