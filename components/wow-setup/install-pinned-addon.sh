#!/usr/bin/env bash

set -euo pipefail

# Installs one add-on from a pinned release archive, replacing its folders:
# FOLDER and any further folders that the release ships with it.
# Called by setup.sh, which holds the pinned versions, URLs, and checksums.
if (($# < 5)); then
  echo 'Usage: install-pinned-addon.sh GAME_DIR FOLDER VERSION URL SHA256 [FOLDER...]' >&2
  exit 2
fi
if ((EUID == 0)); then
  echo 'Run this script as your normal user, without sudo.' >&2
  exit 1
fi
game_dir=$1
folder=$2
version=$3
url=$4
sha256=$5
folders=("$folder" "${@:6}")
if [[ ! -f "$game_dir/Wow.exe" ]]; then
  printf 'WoW not found at %s.\n' "$game_dir" >&2
  exit 1
fi
game_dir=$(realpath -- "$game_dir")

for dependency in curl unzip sha256sum; do
  if ! command -v "$dependency" >/dev/null 2>&1; then
    printf '%s is required but was not found on PATH.\n' "$dependency" >&2
    exit 1
  fi
done

printf '\n==> Installing %s %s (pinned; new releases require a script update)\n' "$folder" "$version"
addons_dir="$game_dir/Interface/AddOns"
mkdir -p -- "$addons_dir"
stage=$(mktemp -d "$addons_dir/.pinned-XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
curl --fail --location --silent --show-error --retry 3 --connect-timeout 20 --max-time 180 \
  "$url" -o "$stage/download.zip"
if ! printf '%s  %s\n' "$sha256" "$stage/download.zip" | sha256sum --check --status; then
  printf '%s checksum mismatch; existing installation was preserved.\n' "$folder" >&2
  exit 1
fi
unzip -q "$stage/download.zip" -d "$stage/unpacked"
for name in "${folders[@]}"; do
  if [[ ! -d "$stage/unpacked/$name" ]]; then
    printf '%s archive does not contain the %s folder.\n' "$folder" "$name" >&2
    exit 1
  fi
done

# Moves the current folders aside, then the new ones in. If a move fails, the
# new folders are removed and the previous ones are put back. A folder that
# cannot be put back stays in the stage folder, which is then kept.
restore() {
  local failed=0
  for name in "${folders[@]}"; do
    if [[ -e "$stage/previous/$name" || -L "$stage/previous/$name" ]]; then
      { rm -rf -- "${addons_dir:?}/$name" && mv -- "$stage/previous/$name" "$addons_dir/$name"; } || failed=1
    elif [[ -e "$stage/new/$name" ]] && ! rm -rf -- "${addons_dir:?}/$name"; then
      printf 'Could not remove the new %s folder; delete %s by hand.\n' \
        "$name" "$addons_dir/$name" >&2
    fi
  done
  if ((failed)); then
    trap - EXIT
    printf 'Could not put back every previous %s folder; the rest are in %s.\n' \
      "$folder" "$stage/previous" >&2
  fi
}
mkdir -- "$stage/previous" "$stage/new"
for name in "${folders[@]}"; do
  target="$addons_dir/$name"
  if [[ -e $target || -L $target ]] && ! mv -- "$target" "$stage/previous/$name"; then
    restore
    exit 1
  fi
done
for name in "${folders[@]}"; do
  if ! mv -- "$stage/unpacked/$name" "$addons_dir/$name"; then
    restore
    exit 1
  fi
  touch -- "$stage/new/$name"
done
