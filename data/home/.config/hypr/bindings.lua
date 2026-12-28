o.bind("SUPER + SHIFT + H", "Move grouped window backward", hl.dsp.group.move_window({ forward = false }))
o.bind("SUPER + SHIFT + L", "Move grouped window forward", hl.dsp.group.move_window({ forward = true }))

-- Omarchy's own dictation keys, such as holding Right Alt, use the same check.
if o.dictation_installed() then
  o.bind("ALT + ESCAPE", "Cancel dictation", "voxtype record cancel")

  -- Only Right Alt dictates, so with Left Alt the key goes on to the app, such as
  -- fzf in a terminal. Checking the held key needs no state that a config reload
  -- could leave behind. "Alt_R + C" would not work: Hyprland would then hold back
  -- the start of dictation until Right Alt is released, in case C follows.
  -- Voxtype keeps the clipboard choice for the next dictation when nothing is
  -- recording, such as after a cancel or a second Alt + C, so check that first.
  -- Letting go of Right Alt then sends a second, plain stop, which changes nothing.
  o.bind("ALT + C", "Copy dictation to clipboard (while holding Right Alt)", function()
    if not hl.is_key_down("Alt_R") then
      return { ok = false }
    end
    hl.exec_cmd('[ "$(voxtype status)" = recording ] && voxtype record stop --clipboard')
  end, { auto_consuming = true })

  -- Reads the dictation history, which setup turns on.
  o.bind("CTRL + ALT + V", "Paste last dictation again", "voxtype paste-last")
end
