# Paste-last dropped letters queue

Branch: `paste-last-dropped-letters`, from `e9a2c70`.

## 1. Repair Ctrl+Alt+V dropping letters

Status: in progress.

Decision: the user reported on 2026-12-28 that Ctrl+Alt+V retypes the last
dictation with letters missing, such as "y name is Goran" for "My name is
Goran". Another paste lost its first letter and one later letter.

- Cause: `voxtype paste-last` starts typing 150 ms after the key press, while
  Ctrl, Alt, or V is often still held. Letters typed meanwhile combine with the
  held keys. A key released during the typing is the likely cause of the later
  missing letter. Voxtype's own `output.wait_for_modifier_release` is on but
  cannot work here: it reads `/dev/input`, and the user is not in the `input`
  group, so it turns itself off (`src/output/modifier_guard.rs` in Voxtype
  1.4.4). Whether the typing overlapped the held keys was inferred from the
  code, not measured.
- Expected: the whole text is typed, however long the keys are held.
- Repair: the shortcut waits in Hyprland until Ctrl, Alt, and V are all
  released, checked with `hl.is_key_down` from an `hl.timer`, and only then runs
  `voxtype paste-last`. Both functions are in Hyprland's shipped Lua stub. A
  second press while it waits starts no second paste. The shortcut and its
  description stay the same, and the Super+K menu can still run it.
- Rejected: a longer fixed `--delay-ms`, which still fails when the keys are held
  longer, and adding the user to the `input` group, which lets every program
  they run read all keyboard input.
- Reproduction: hold Ctrl+Alt+V for about a second after dictating. Letters are
  missing. Only the user can run it, because it needs real keys.

Footprint: `data/home/.config/hypr/bindings.lua`.

Depends on: nothing.

Model: a fork of the main session, because it is a few lines with a settled
design.

Times: started 2026-12-28 13:56.
