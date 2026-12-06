#!/usr/bin/env bash

set -euo pipefail

# Brings a machine's media players to the state a new Omarchy 4.6 install has.
# Omarchy 4.6 opens images, video, and music in Omaview through its system
# defaults, so the user's ~/.config/mimeapps.list needs no media lines. Run it
# manually once on each machine that has them; setup does not run it. Every
# step is safe to repeat. mpv stays installed, because owe, Omarchy's wallpaper
# engine, requires it.

mimeapps=$HOME/.config/mimeapps.list

# Remove only the media lines that name mpv, imv, or Omaview. A line matches
# when its MIME type is an image, video, or audio type, or application/ogg, and
# one of its ';'-separated handlers is one of those desktop entries. Other lines
# and sections stay as they are. The file is rewritten only when a line goes,
# and it is removed when nothing else is left in it, as on a new install.
if [[ -f $mimeapps ]]; then
  filtered=$(mktemp)
  trap 'rm -f -- "$filtered"' EXIT
  awk '
    BEGIN {
      split("mpv.desktop imv.desktop omaview.desktop", names, " ")
      for (i in names) media_handler[names[i]] = 1
    }
    {
      eq = index($0, "=")
      if (eq > 0) {
        mime_type = substr($0, 1, eq - 1)
        if (mime_type ~ /^(image|video|audio)\// || mime_type == "application/ogg") {
          handler_count = split(substr($0, eq + 1), handlers, ";")
          for (i = 1; i <= handler_count; i++) {
            if (handlers[i] in media_handler) next
          }
        }
      }
      print
    }
  ' "$mimeapps" > "$filtered"

  if ! cmp -s -- "$mimeapps" "$filtered"; then
    if [[ -s $filtered ]]; then
      cat -- "$filtered" > "$mimeapps"
    else
      rm -f -- "$mimeapps"
    fi
    printf 'Removed the mpv, imv, and Omaview media lines from %s.\n' "$mimeapps"
  fi
fi

# Remove mpv's leftover configuration and its shader cache. Both are absent on a
# new install, and a missing directory is not an error.
rm -rf -- "$HOME/.config/mpv" "$HOME/.cache/mpv"

printf 'Media player migration to Omarchy 4.6 complete.\n'
