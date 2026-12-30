# SSH prompt badge queue

Show which machine a terminal is on when it is reached over SSH, and leave
local prompts unchanged. Agreed on 2026-12-30. One fork does both items, in
order.

## 1. Badge in the shell prompt

- Status: in progress
- Decision: add `data/home/.config/starship.toml`, a copy of Omarchy's
  `/usr/share/omarchy/config/starship.toml` with `$hostname` first in
  `format`, outside the styled group, and a `[hostname]` section with
  `ssh_only = true`, format `[ $hostname ]($style) ` and style
  `bold fg:black bg:yellow`. Setup's copy of `data/home/` installs it. The
  prompt without SSH must be the same as with Omarchy's file.
- Footprint: `data/home/.config/starship.toml`
- Depends on: none
- Model: fork on the session's model, a small change
- Times: started 2026-12-30 16:20

## 2. Badge in Claude Code's status line

- Status: in progress
- Decision: `data/home/.claude/statusline-command.sh` starts with the same
  badge (bold black on yellow, the hostname up to its first dot, a space on
  each side inside the block and one space after it) when `SSH_CONNECTION` is
  set. The output without SSH stays the same.
- Footprint: `data/home/.claude/statusline-command.sh`
- Depends on: 1
- Model: fork on the session's model, a small change
- Times: started 2026-12-30 16:20
