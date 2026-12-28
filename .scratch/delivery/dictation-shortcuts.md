# Dictation shortcuts queue

Branch: `dictation-shortcuts`, from `938bd7a`.

## 1. Dictation cancel, clipboard, and recovery shortcuts

Status: integrated on the branch. Waiting for the user to try it with real keys.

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
