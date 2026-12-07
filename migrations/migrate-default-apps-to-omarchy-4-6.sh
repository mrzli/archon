#!/usr/bin/env bash

set -euo pipefail

# Brings a machine's media players to the state a new Omarchy 4.6 install has.
# Omarchy 4.6 opens images, video, and music in Omaview through its system
# defaults, so the user's ~/.config/mimeapps.list needs no mpv, imv, or Omaview
# handlers. Run it manually once on each machine that has them; setup does not
# run it. Every step is safe to repeat. mpv stays installed, because owe,
# Omarchy's wallpaper engine, requires it.

mimeapps=$HOME/.config/mimeapps.list

# Remove the mpv, imv, and Omaview handlers from the media lines: an image,
# video, or audio type, or application/ogg. A line keeps its other handlers and
# is dropped only when none is left. Other lines and sections stay as they are.
# awk exits 0 when it changed a line and 1 when it changed none, so the file is
# rewritten only when something changes. A file left with no lines at all is
# removed, as on a new install. A file that keeps only section headers stays.
if [[ -f $mimeapps ]]; then
  filtered=$(mktemp)
  trap 'rm -f -- "$filtered"' EXIT
  status=0
  awk '
    function trim(text) {
      gsub(/^[ \t]+|[ \t]+$/, "", text)
      return text
    }
    BEGIN {
      split("mpv.desktop imv.desktop omaview.desktop", names, " ")
      for (i in names) media_handler[names[i]] = 1
      changed = 0
    }
    {
      eq = index($0, "=")
      if (eq == 0) { print; next }
      mime_type = trim(substr($0, 1, eq - 1))
      if (!(mime_type ~ /^(image|video|audio)\// || mime_type == "application/ogg")) { print; next }
      handler_count = split(substr($0, eq + 1), handlers, ";")
      kept = ""
      dropped = 0
      for (i = 1; i <= handler_count; i++) {
        handler = trim(handlers[i])
        if (handler == "") continue
        if (handler in media_handler) {
          dropped = 1
        } else {
          kept = kept handler ";"
        }
      }
      if (!dropped) { print; next }
      changed = 1
      if (kept != "") print mime_type "=" kept
    }
    END { exit (changed ? 0 : 1) }
  ' "$mimeapps" > "$filtered" || status=$?

  if (( status == 0 )); then
    if [[ -s $filtered ]]; then
      cat -- "$filtered" > "$mimeapps"
    else
      rm -f -- "$mimeapps"
    fi
    printf 'Removed the mpv, imv, and Omaview handlers from %s.\n' "$mimeapps"
  elif (( status != 1 )); then
    printf 'Could not read %s.\n' "$mimeapps" >&2
    exit "$status"
  fi
fi

# Remove mpv's leftover configuration and its shader cache. Both are absent on a
# new install, and a missing directory is not an error.
rm -rf -- "$HOME/.config/mpv" "$HOME/.cache/mpv"

# A new install has mpv as a dependency of owe, not as a package the user chose.
# This marks it that way in the package database only; no file changes. Only
# mpv that something still requires is marked, so it never becomes an orphan.
# Once it is a dependency, pacman no longer lists it as explicit, so a rerun
# skips it.
if pacman -Qe mpv >/dev/null 2>&1; then
  required_by=$(LC_ALL=C pacman -Qi mpv | sed -n 's/^Required By *: *//p')
  if [[ -n $required_by && $required_by != None ]]; then
    sudo pacman -D --asdeps mpv
  fi
fi

printf 'Media player migration to Omarchy 4.6 complete.\n'
