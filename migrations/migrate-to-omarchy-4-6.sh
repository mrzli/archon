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
# replaces. Also remove git-delta, Alacritty and EasyEffects, which were
# installed or tried earlier, are no longer used, and are not in a new install.
# The same goes for lazydocker, which a new install does not have, and for the
# wget, bc, dmidecode, xmlstarlet and libqalculate tools, which nothing in
# Omarchy 4.6 calls.
# Packages that are absent are skipped. The drop is one pacman transaction: if
# another package requires one of them, nothing is removed and the script
# stops, and running it again after resolving that is safe. mpv stays because
# owe requires it, and plymouth stays because omarchy-settings requires it.
omarchy pkg drop udiskie ttf-ia-writer xorg-xsetroot moonlight-qt noto-fonts-cjk git-delta alacritty easyeffects \
  lazydocker wget bc dmidecode xmlstarlet libqalculate

# The Alacritty and Docker launchers stay in the user's applications after
# their packages go. A new 4.6 install has neither lazydocker nor its Docker
# launcher, and Omarchy binds its Docker key only while lazydocker is
# installed. The launcher refresh below copies Alacritty's only while Alacritty
# is installed.
rm -f -- "$HOME/.local/share/applications/Alacritty.desktop" "$HOME/.local/share/applications/Docker.desktop"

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

# A new install has no leftover .pacnew files. Take the newer versions of
# Omarchy's file watcher limits and of tpm2-tss's TPM profiles, which a new
# install has. The Arch copies of mirrorlist, locale.gen and wireless-regdom
# would undo what a new install configures: Omarchy's mirror, the en_US.UTF-8
# locale, and the wireless region. Keep those files and drop the copies.
for config in /etc/sysctl.d/90-omarchy-file-watchers.conf \
  /etc/tpm2-tss/fapi-profiles/P_ECCP384SHA384.json /etc/tpm2-tss/fapi-profiles/P_RSA3072SHA384.json; do
  if [[ -e $config.pacnew ]]; then
    sudo mv -- "$config.pacnew" "$config"
  fi
done
sudo rm -f -- /etc/pacman.d/mirrorlist.pacnew /etc/locale.gen.pacnew /etc/conf.d/wireless-regdom.pacnew

# Copy in the launchers a new 4.6 install has, such as Activity Monitor and
# Herdr, replacing same-named ones with Omarchy's versions. This also brings
# back Basecamp, HEY, Spotify and Netflix, which setup removes.
omarchy-refresh-applications

# An older Omarchy version created the Figma and GitHub web apps. Omarchy 4.6
# no longer ships them, and they are not used.
for webapp in Figma GitHub; do
  if [[ -e $HOME/.local/share/applications/$webapp.desktop ]]; then
    OMARCHY_REMOVE_NOTIFY=false omarchy webapp remove "$webapp"
  fi
done

printf 'Migration to Omarchy 4.6 complete. Run arc setup next, which removes Basecamp, HEY, Spotify and Netflix again, as after a new install.\n'
