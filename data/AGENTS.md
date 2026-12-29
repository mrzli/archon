# System Files

Setup does not copy `system/` as a whole. Give each file there its own setup
step, which uses `sudo` only when the installed file is missing or different.

# VS Code Settings

In `home/.config/Code/User/settings.json`, order general top-level settings
alphabetically by setting key. Place language-specific blocks after all general
settings. Order these blocks alphabetically by language identifier, such as
`[markdown]` before `[typescript]`.

# Hyprland Shortcuts

Give every shortcut in `home/.config/hypr/bindings.lua` a description that
starts with `Archon: ` and says what the shortcut does, such as
`Archon: Cancel dictation`. Omarchy's keybindings menu (Super+K) shows this
text, so typing "archon" there lists only the user's own shortcuts.

When you add or change a shortcut, add or update its description in the same
change. The menu reads the active shortcuts, so a removed one disappears from it
and there is no separate list to maintain.

# Global Agent Instructions

Keep `home/.agents/AGENTS.md` independent of any skill collection or script.
Describe the activity or the kind of skill, such as "review the change" or "a
skill for writing text", not the name of a specific skill or script. That file
already tells agents to use the skill that fits the task best, so naming a skill
adds nothing.
