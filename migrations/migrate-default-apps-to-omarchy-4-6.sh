#!/usr/bin/env bash

set -euo pipefail

# Brings a machine's default applications to the state a new Omarchy 4.6 install
# has. Run it manually once on each machine; setup does not run it. Run it from a
# terminal in your normal desktop session, because it reads that session's
# XDG_DATA_DIRS, which includes directories such as the ones Flatpak adds. Every
# step is safe to repeat. mpv stays installed, because owe, Omarchy's wallpaper
# engine, requires it.

mimeapps=$HOME/.config/mimeapps.list
data_home=${XDG_DATA_HOME:-$HOME/.local/share}
IFS=: read -r -a data_dirs <<< "${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"

# Collect the desktop file IDs from the applications directories. The XDG Base
# Directory spec says a relative path is invalid and must be ignored, so only
# absolute directories count. A desktop file ID replaces each '/' in its path
# with '-', so a-b.desktop also matches applications/a/b.desktop. find fails when
# a directory cannot be read, and the script then stops before it changes
# anything, so no handler is removed on a guess.
workdir=$(mktemp -d)
trap 'rm -rf -- "$workdir"' EXIT
desktop_ids=$workdir/desktop-ids
filtered=$workdir/mimeapps.list

: > "$desktop_ids"
found_dirs=0
for dir in "$data_home" "${data_dirs[@]}"; do
  [[ $dir == /* && -d $dir/applications ]] || continue
  found_dirs=$((found_dirs + 1))
  find -L "$dir/applications" -name '*.desktop' -printf '%P\n' | sed 's|/|-|g' >> "$desktop_ids"
done

# With no applications directory at all, every handler would look missing, so
# the script stops before it changes anything, including the mpv steps below.
if (( found_dirs == 0 )); then
  printf 'No applications directory exists under XDG_DATA_HOME or XDG_DATA_DIRS; nothing was changed.\n' >&2
  exit 1
fi

# Remove handlers from every line of mimeapps.list, in any section. Omarchy 4.6
# opens images, video, and music in Omaview through its system defaults, so a
# handler is removed when it is an mpv, imv, or Omaview media handler on an image,
# video, or audio type or on application/ogg. A handler is also removed when no
# desktop file for it was collected, such as an uninstalled app or a web app that
# setup removed.
# A line keeps its other handlers and is dropped only when none is left.
# Comments, section headers, and lines without an '=' stay as they are. A file
# left with no lines at all is removed, as on a new install, and a file that
# keeps only section headers stays.
if [[ -f $mimeapps ]]; then
  # awk exits 0 when it changed a line and 1 when it changed none, so the file is
  # rewritten only when something changes.
  status=0
  awk -v desktop_ids="$desktop_ids" '
    function trim(text) {
      gsub(/^[ \t]+|[ \t]+$/, "", text)
      return text
    }
    BEGIN {
      split("mpv.desktop imv.desktop omaview.desktop", names, " ")
      for (i in names) media_handler[names[i]] = 1
      while ((getline installed_id < desktop_ids) > 0) installed[installed_id] = 1
      close(desktop_ids)
      changed = 0
    }
    {
      eq = index($0, "=")
      if (eq == 0 || $0 ~ /^[ \t]*(#|\[)/) { print; next }
      mime_type = trim(substr($0, 1, eq - 1))
      is_media = mime_type ~ /^(image|video|audio)\// || mime_type == "application/ogg"
      handler_count = split(substr($0, eq + 1), handlers, ";")
      kept = ""
      dropped = 0
      for (i = 1; i <= handler_count; i++) {
        handler = trim(handlers[i])
        if (handler == "") continue
        if ((is_media && handler in media_handler) || !(handler in installed)) {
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
      printf 'Removed stale handlers from %s.\n' "$mimeapps"
    else
      rm -f -- "$mimeapps"
      printf 'Removed %s, which has no handlers left.\n' "$mimeapps"
    fi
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

printf 'Default apps migration to Omarchy 4.6 complete.\n'
