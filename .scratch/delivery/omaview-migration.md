# Queue: media-player migration to the Omarchy 4.6 state

Branch: `omaview-migration`, base `372ebb7`.

## 1. Migration to the fresh Omarchy 4.6 media-player state

- **Decision:** Add a one-time script in `migrations/` that brings a machine's
  media-player state to what a fresh Omarchy 4.6 install has. Omarchy 4.6
  opens images, video, and music in Omaview through its system defaults
  (`/usr/share/applications/mimeapps.list`); a fresh install writes no media
  lines into `~/.config/mimeapps.list`. The script:
  - removes lines from `~/.config/mimeapps.list` whose MIME type starts with
    `image/`, `video/`, or `audio/`, or is `application/ogg`, and whose value
    names `mpv.desktop`, `imv.desktop`, or `omaview.desktop`, keeping every
    other line and section untouched; tolerates a missing file;
  - removes the leftover `~/.config/mpv` directory and the shader cache in
    `~/.cache/mpv`, succeeding when they are absent;
  - keeps mpv installed: on a fresh 4.6 install owe, Omarchy's wallpaper
    engine, depends on mpv.
  - Also marks mpv as a dependency (`pacman -D --asdeps`) when it is explicitly installed and something requires it, as on a fresh install.
  - Must be safe to run twice. Follow the conventions of earlier migrations
    in Git history (for example `git show 3b9c4f6`, the removed
    `migrations/migrate-to-omarchy-4-6.sh`) for naming, structure, and docs.
  - Model: cheapest tier (contained single script); review on middle tier,
    plus the trial review on the most capable tier.
- **Footprint:** `migrations/`, possibly `docs/` mentions of migrations,
  `tests/` if migrations are tested.
- **Depends on:** none.
- **Status:** integrated on `omaview-migration` (not yet in master).
- **Commits:** badbf6e, 29c292b, f9f469f, bf7eb61.
- **Times:** started 2026-12-07 00:47, integrated 00:56 (9 min); implementer 131 s + 2 fix rounds (264 s, 75 s).
- **Measurements:** Haiku; no restarts or takeovers; first check run passed. Implementer-run Sonnet review: 0 blocking, 1 major (headers-only file, settled as keep), 3 minor, nits. Main Sonnet review of 29c292b: 0/0/2 minor/1 nit (orphan guard, pacman -D). Opus review of all: 0/0/1 minor (whitespace)/4 nits; Opus caught the whitespace case Sonnet missed. Sonnet review of f9f469f: 0/0/0/2 nits (locale applied). Fix rounds: 2 on Haiku, no escalation. Tokens: implementer 139k, reviews 51k (Sonnet), 55k (Opus), 48k (Sonnet).

## 2. Remove file-type entries that name launchers that do not exist

- **Decision:** Extend `migrations/migrate-media-players-to-omarchy-4-6.sh` (renamed in item 2 to `migrations/migrate-default-apps-to-omarchy-4-6.sh`
  (or rename it if its name no longer fits, updating its test) so it also
  removes, from every line of `~/.config/mimeapps.list` in any section, each
  handler whose desktop file cannot be found in `$XDG_DATA_HOME/applications`
  (default `~/.local/share/applications`) or `<dir>/applications` for each
  dir in `$XDG_DATA_DIRS` (default `/usr/local/share:/usr/share`), following
  the desktop-entry ID rule (an ID `a-b.desktop` may live at `a/b.desktop`).
  A line is dropped only when no handler remains. Examples on the user's
  machine: `x-scheme-handler/postman=Postman.desktop` (Postman uninstalled)
  and `x-scheme-handler/mailto=HEY.desktop` (Archon setup removes the HEY web
  app). Keep the existing rules: no rewrite when nothing changes, repeat-safe.
  Model: cheapest tier; review on middle tier plus the trial Opus review.
- **Footprint:** the migration and `tests/migrate_media_players_test.rb`.
- **Depends on:** 1 (integrated).
- **Status:** integrated on `omaview-migration` (not yet in master).
- **Commits:** fd114e0, 63936c7, 6256eca, 0065970, bde801f.
- **Times:** started 2026-12-07 02:09, integrated 02:19 (10 min); implementer 284 s + 2 fix rounds (65 s, 110 s).
- **Measurements:** Haiku; no restarts or takeovers; first check run passed. Implementer-run Sonnet review: 0/0/1 minor (unreadable dir untested, fixed)/1 nit. Guard added on request (destructive edge case). Sonnet review of 0065970: 0/0/3 minor/2 nits. Opus review of all: 0/0/3 minor/2 nits; Opus alone caught the XDG_DATA_DIRS session dependence and relative paths. Sonnet review of bde801f: 0/0/0/1 nit. Fix rounds: 2 on Haiku, no escalation. Tokens: implementer 164k, reviews 49k, 58k (Opus), 55k.
