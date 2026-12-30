# SSH prompt badge queue

Show which machine a terminal is on when it is reached over SSH, and leave
local prompts unchanged. Agreed on 2026-12-30. One fork does both items, in
order.

## 1. Badge in the shell prompt

- Status: integrated
- Decision: add `data/home/.config/starship.toml`, a copy of Omarchy's
  `/usr/share/omarchy/config/starship.toml` with `$hostname` first in
  `format`, outside the styled group, and a `[hostname]` section with
  `ssh_only = true`, format `[ $hostname ]($style) ` and style
  `bold fg:black bg:yellow`. Setup's copy of `data/home/` installs it. The
  prompt without SSH must be the same as with Omarchy's file.
- Footprint: `data/home/.config/starship.toml`
- Depends on: none
- Model: fork on the session's model, a small change
- Commits: 2bf65c5, ce8f1a9
- Times: started 2026-12-30 16:20, integrated 2026-12-30 16:22, 2 min
  (both items: implementer 59 s, review 37 s)
- Measurements: fork on Opus 5.6, no restarts, first run of the checks passed,
  94k tokens for both items. Review on Opus: 1 major (inside Herdr the badge
  shows how the server was started; passed to the user, not fixed), 1 minor
  (the source of starship.toml, fixed), no fix rounds beyond that.

## 2. Badge in Claude Code's status line

- Status: integrated
- Decision: `data/home/.claude/statusline-command.sh` starts with the same
  badge (bold black on yellow, the hostname up to its first dot, a space on
  each side inside the block and one space after it) when `SSH_CONNECTION` is
  set. The output without SSH stays the same.
- Footprint: `data/home/.claude/statusline-command.sh`
- Depends on: 1
- Model: fork on the session's model, a small change
- Commits: 5184bf1
- Times: started 2026-12-30 16:20, integrated 2026-12-30 16:22, 2 min
  (both items: implementer 59 s, review 37 s)
- Measurements: see item 1
