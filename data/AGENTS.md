# VS Code Settings

In `home/.config/Code/User/settings.json`, order general top-level settings
alphabetically by setting key. Place language-specific blocks after all general
settings. Order these blocks alphabetically by language identifier, such as
`[markdown]` before `[typescript]`.

# Project Files

Files under `data/home/projects/` are managed by Archon. Edit them here, not in
their copies in the home directory, because setup overwrites those copies.

# Global Agent Instructions

Keep `home/.codex/AGENTS.md` independent of any skill collection or script.
Describe the activity or the kind of skill, such as "review the change" or "a
skill for writing text", not the name of a specific skill or script. That file
already tells agents to use the skill that fits the task best, so naming a skill
adds nothing.
