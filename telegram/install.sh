#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Let Telegram (Flatpak) use the tablet's cameras. Run it on the tablet as your normal user, without sudo.
# usage: ./install.sh             install or update
#        ./install.sh uninstall   remove it again
set -euo pipefail; export LC_ALL=C
app=org.telegram.desktop
dir=$HOME/.var/app/$app/camera
lib=$dir/libpw-v4l2.so

[ "$(id -u)" != 0 ] || { echo "Run this without sudo: the settings are for your own user."; exit 1; }
flatpak info $app > /dev/null 2>&1 || { echo "Telegram is not installed as a Flatpak ($app)."; exit 1; }

if [ "${1:-}" = uninstall ]; then
  # Without other settings of yours, go back to a clean state. Otherwise switch off only these two.
  other=$(flatpak override --user --show $app | grep -vE '^(\[.*\]|filesystems=xdg-run/pipewire-0;|LD_PRELOAD=.*/libpw-v4l2.so|)$' || true)
  if [ -z "$other" ]; then
    flatpak override --user --reset $app
  else
    flatpak override --user --unset-env=LD_PRELOAD --nofilesystem=xdg-run/pipewire-0 $app
  fi
  rm -f "$lib"
  echo "Removed. Quit Telegram completely and start it again."
  exit 0
fi
cd "$(dirname "$0")"
[ -f libpw-v4l2.so ] || { echo "libpw-v4l2.so is missing. Build it with build.sh first."; exit 1; }
mkdir -p "$dir"
install -m 644 libpw-v4l2.so "$lib"
flatpak override --user --filesystem=xdg-run/pipewire-0 --env=LD_PRELOAD="$lib" $app
echo "Done. Quit Telegram completely and start it again."
echo "Then look at Settings > Advanced > Call settings."
