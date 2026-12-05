#!/usr/bin/env bash

set -euo pipefail

# Brings a machine installed before Omarchy 4.6 to the defaults a new 4.6
# install has. Run it manually once on each such machine; setup does not run
# it. Every step is safe to repeat. Take a snapshot before running it, because
# it may rebuild the boot image.

# New installs open text files in Plain, and setup leaves the default editor
# alone. Setting the default also points every text file type at the editor
# handler.
omarchy pkg add plain
omarchy default editor plain

# Remove packages a new install no longer has: the Udiskie automounter, the iA
# Writer fonts, xsetroot, Moonlight, and the CJK fonts that noto-fonts-cjk-vf
# replaces. Packages that are absent are skipped. The drop is one pacman
# transaction: if another package requires one of them, nothing is removed and
# the script stops, and running it again after resolving that is safe. mpv
# stays because owe requires it, and plymouth stays because omarchy-settings
# requires it.
omarchy pkg drop udiskie ttf-ia-writer xorg-xsetroot moonlight-qt noto-fonts-cjk

# New installs use Google Chrome instead of Chromium. Remove Chromium only once
# Chrome is installed and Chromium is no longer the default browser.
if pacman -Q google-chrome >/dev/null 2>&1 && [[ $(omarchy-cmd-default-browser || true) != chromium.desktop ]]; then
  omarchy pkg drop chromium
else
  printf 'Chromium stays until Google Chrome is installed and set as the default browser. Run this script again after that to remove it.\n'
fi

# Omarchy switched the login screen to greetd, but SDDM keeps running until the
# next boot, so remove it only once greetd runs. Its leftover configuration,
# which no package owns and a new install lacks, goes with it.
if systemctl is-active --quiet greetd.service; then
  omarchy pkg drop sddm
  sudo rm -f -- /etc/sddm.conf.d/autologin.conf /etc/sddm.conf.d/99-omarchy-login.conf \
    /etc/sddm.conf.d/10-wayland.conf.pacnew /etc/sddm.conf.d/10-wayland.conf.pacsave
  if [[ -d /etc/sddm.conf.d ]]; then
    sudo rmdir --ignore-fail-on-non-empty /etc/sddm.conf.d
  fi
else
  printf 'SDDM stays until the machine reboots into the greetd login screen. Run this script again after rebooting to remove it.\n'
fi

# Add packages a new install has. noto-fonts-cjk-vf conflicts with
# noto-fonts-cjk, so it comes after the drop above.
omarchy pkg add noto-fonts-cjk-vf terminus-font fcitx5-table-extra maplemono-nf-cn-basic

# Pacman kept a locally changed omarchy_hooks.conf and saved Omarchy's version
# beside it. The old file pins Plymouth's hooks line, so the boot image still
# draws Plymouth instead of Omarchy's 4.6 boot splash. resume comes from
# omarchy_resume.conf either way. Take Omarchy's version and rebuild every
# kernel's image. The .pacnew copy stays until the rebuild succeeds, so a rerun
# retries a failed rebuild. This does not handle the ASUS Zenbook A16, whose
# kernel command line also needs plymouth.enable=0 removed.
hooks_pacnew=/etc/mkinitcpio.conf.d/omarchy_hooks.conf.pacnew
if [[ -e $hooks_pacnew ]]; then
  sudo cp -- "$hooks_pacnew" /etc/mkinitcpio.conf.d/omarchy_hooks.conf
  if ! sudo omarchy-boot-rebuild; then
    printf 'A boot image was not rebuilt. Fix the error above and run this script again before rebooting.\n' >&2
    exit 1
  fi
  sudo rm -f -- "$hooks_pacnew"
  printf 'The boot image now uses the Omarchy boot splash. Reboot, then check the disk password prompt and the login screen.\n'
fi

# A new install has no leftover .pacnew files. Take Omarchy's version of the
# file watcher limits, which only adds a comment. The Arch packages' copies
# would undo what a new install also configures: Omarchy's mirror, the
# en_US.UTF-8 locale, and the wireless region. The TPM profiles hold the same
# values in another spelling. Keep the configured files and drop the copies.
watchers_pacnew=/etc/sysctl.d/90-omarchy-file-watchers.conf.pacnew
if [[ -e $watchers_pacnew ]]; then
  sudo mv -- "$watchers_pacnew" /etc/sysctl.d/90-omarchy-file-watchers.conf
fi
sudo rm -f -- /etc/pacman.d/mirrorlist.pacnew /etc/locale.gen.pacnew /etc/conf.d/wireless-regdom.pacnew \
  /etc/tpm2-tss/fapi-profiles/P_ECCP384SHA384.json.pacnew /etc/tpm2-tss/fapi-profiles/P_RSA3072SHA384.json.pacnew

printf 'Migration to Omarchy 4.6 complete.\n'
