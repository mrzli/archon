#!/usr/bin/env bash

set -euo pipefail

# Brings a machine installed before Omarchy 4.6 to the defaults a new 4.6
# install has. Run it manually once on each such machine; setup does not run
# it. Every step is safe to repeat.

# New installs open text files in Plain, and setup leaves the default editor
# alone. Setting the default also points every text file type at the editor
# handler.
omarchy pkg add plain
omarchy default editor plain

# Remove packages a new install no longer has: Chromium (Google Chrome is the
# browser), the Udiskie automounter, the iA Writer fonts, xsetroot, Moonlight,
# and the CJK fonts that noto-fonts-cjk-vf replaces. Packages that are absent
# are skipped. mpv stays because owe requires it, and plymouth stays because
# omarchy-settings requires it.
omarchy pkg drop chromium udiskie ttf-ia-writer xorg-xsetroot moonlight-qt noto-fonts-cjk

# Omarchy switched the login screen to greetd, but SDDM keeps running until the
# next boot, so remove it only once greetd runs.
if systemctl is-active --quiet greetd.service; then
  omarchy pkg drop sddm
else
  printf 'SDDM stays until the machine reboots into the greetd login screen. Run this script again after rebooting to remove it.\n'
fi

# Add packages a new install has. noto-fonts-cjk-vf conflicts with
# noto-fonts-cjk, so it comes after the drop above.
omarchy pkg add noto-fonts-cjk-vf terminus-font fcitx5-table-extra maplemono-nf-cn-basic

printf 'Migration to Omarchy 4.6 complete.\n'
