-- Start every description with "Archon: ", so typing "archon" in Omarchy's
-- keybindings menu (Super + K) lists the shortcuts from this file.

o.bind("SUPER + SHIFT + H", "Archon: Move grouped window backward", hl.dsp.group.move_window({ forward = false }))
o.bind("SUPER + SHIFT + L", "Archon: Move grouped window forward", hl.dsp.group.move_window({ forward = true }))

-- Omarchy's own dictation keys, such as holding Right Alt, use the same check.
if o.dictation_installed() then
  -- With the Croatian layout active, Right Alt is AltGr and does not set the Alt
  -- modifier. So Alt + Escape and Alt + C ignore modifiers and check which key is
  -- held, and pass the key on to the app when the check fails.
  local function cancel_dictation()
    if not (hl.is_key_down("Alt_L") or hl.is_key_down("Alt_R")) then
      return { ok = false }
    end
    hl.exec_cmd("voxtype record cancel")
  end
  -- Lets Omarchy's keybindings menu run it.
  o.bind_commands[cancel_dictation] = "voxtype record cancel"
  o.bind("ALT + ESCAPE", "Archon: Cancel dictation", cancel_dictation, { ignore_mods = true, auto_consuming = true })

  -- Only Right Alt dictates, so with Left Alt the key goes on to the app, such as
  -- fzf in a terminal. Checking the held key needs no state that a config reload
  -- could leave behind. "Alt_R + C" would not work: Hyprland would then hold back
  -- the start of dictation until Right Alt is released, in case C follows.
  -- Voxtype keeps the clipboard choice for the next dictation when nothing is
  -- recording, such as after a cancel or a second Alt + C, so check that first.
  -- Letting go of Right Alt then sends a second, plain stop, which changes nothing.
  -- The check uses "test" because Hyprland reads a leading "[...]" in a command as
  -- window rules and removes it.
  o.bind("ALT + C", "Archon: Copy dictation to clipboard (while holding Right Alt)", function()
    if not hl.is_key_down("Alt_R") then
      return { ok = false }
    end
    hl.exec_cmd('test "$(voxtype status)" = recording && voxtype record stop --clipboard')
  end, { ignore_mods = true, auto_consuming = true })

  -- Reads the dictation history, which setup turns on.
  o.bind("CTRL + ALT + V", "Archon: Paste last dictation again", "voxtype paste-last")
end
