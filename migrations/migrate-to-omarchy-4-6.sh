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
  printf 'The boot image now uses the Omarchy boot splash.\n'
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

# Removing a package leaves its files in the home directory, and a new install
# has none of these: the settings of programs removed now or earlier, the
# backups the Omarchy 4.0 upgrade left, and Omarchy's audit log of scale
# changes, which nothing reads.
rm -rf -- \
  "$HOME/.config/imv" "$HOME/.config/nautilus" "$HOME/.config/easyeffects" \
  "$HOME/.config/qalculate" "$HOME/.config/Signal" "$HOME/.config/xournalpp" \
  "$HOME/.local/share/nautilus" "$HOME/.local/share/nautilus-python" "$HOME/.local/share/sddm" \
  "$HOME/.local/share/easyeffects" "$HOME/.local/share/qalculate" \
  "$HOME/.local/state/omarchy/monitors/scaling"

# Archon used to copy the agent instructions to ~/.claude/CLAUDE.md and
# ~/.codex/AGENTS.md. Omarchy 4.6 links each of them to ~/.agents/AGENTS.md
# instead, and would keep a regular file there as a .bak copy. Delete only
# regular files, so a link, which Omarchy made, stays. arc setup, which the
# final message asks for, installs the shared file and links them.
for instructions in "$HOME/.claude/CLAUDE.md" "$HOME/.codex/AGENTS.md"; do
  if [[ -f $instructions && ! -L $instructions ]]; then
    rm -f -- "$instructions"
  fi
done

# The 4.0 upgrade's backups sit beside the files they saved, directly in the
# home directory and anywhere under ~/.config and ~/.local/share. Unreadable
# directories, such as rootless container storage, are skipped, because the 4.0
# upgrade could not have written a backup there. A matched directory is deleted
# without descending into it.
find "$HOME" -mindepth 1 -maxdepth 1 -name '*.omarchy-upgrade-to-quattro.*' -exec rm -rf -- {} +
for backup_root in "$HOME/.config" "$HOME/.local/share"; do
  if [[ -d $backup_root ]]; then
    find "$backup_root" -type d ! -readable -prune -o \
      -name '*.omarchy-upgrade-to-quattro.*' -prune -exec rm -rf -- {} +
  fi
done

# Once Chromium is gone, a new install's ~/.config/chromium holds only Omarchy's
# Preferences file and the native messaging hosts of Omarchy's browser
# extensions. The profile may still hold bookmarks or passwords that Chrome
# lacks, so replace the rest only after the user confirms at a terminal.
chromium_profile=$HOME/.config/chromium
chromium_preferences=/usr/share/omarchy/config/chromium/Default/Preferences
chromium_extra=""
if [[ -d $chromium_profile ]]; then
  chromium_extra=$(find "$chromium_profile" -mindepth 1 -path "$chromium_profile/NativeMessagingHosts" -prune -o \
    -not -path "$chromium_profile/Default" -not -path "$chromium_profile/Default/Preferences" -print -quit)
fi
if [[ -n $chromium_extra ]] && ! pacman -Q chromium >/dev/null 2>&1; then
  if pgrep -x chromium >/dev/null; then
    printf 'The Chromium profile was kept, because Chromium is running. Close Chromium and run this script again.\n'
  elif [[ ! -f $chromium_preferences ]]; then
    printf 'The Chromium profile was kept, because Omarchy'"'"'s %s is missing.\n' "$chromium_preferences"
  elif [[ ! -t 0 ]]; then
    printf 'The Chromium profile was kept, because removing it needs confirmation. Run this script again from a terminal.\n'
  else
    read -r -p 'Delete the Chromium profile? Answer y only if Chrome already has everything you need from Chromium, such as bookmarks and passwords. [y/N] ' answer || answer=""
    if [[ $answer == [yY] ]]; then
      find "$chromium_profile" -mindepth 1 -maxdepth 1 -not -name NativeMessagingHosts -exec rm -rf -- {} +
      mkdir -p -- "$chromium_profile/Default"
      cp -- "$chromium_preferences" "$chromium_profile/Default/Preferences"
    else
      printf 'The Chromium profile was kept. Run this script again to be offered its removal again.\n'
    fi
  fi
fi

# A new 4.6 install boots with systemd-boot, but switching an existing machine
# from Limine is interactive and ends in a trial boot, so the user runs it.
# omarchy-boot-switch only moves the boot loader; Secure Boot stays off, as on
# a new install.
printf 'Migration to Omarchy 4.6 complete. Next:\n'
printf '1. Run arc setup, which removes Basecamp, HEY, Spotify and Netflix again, as after a new install.\n'
printf '2. Reboot, check the boot screen, the disk password prompt and the login screen, and run this script again if it asked you to.\n'
printf '3. Once you are satisfied with the migrated system, switch the boot loader from Limine to systemd-boot, which a new install uses, by running omarchy-boot-switch in a terminal. Finishing the switch deletes the snapshots taken before it, including the one taken for this migration. It boots systemd-boot once on trial: if that boot fails or hangs, reset the machine to get back to Limine. The boot after that finishes the switch and removes Limine.\n'
