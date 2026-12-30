#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Set up the cameras of a scarlet tablet (ASUS CT100, Acer Tab 10) with velvetOS on Debian 13 or 14.
# usage: sudo bash install.sh             install; run it again after a kernel update
#        sudo bash install.sh uninstall   go back to Debian's packages
# It adds camera drivers to the kernel you have; the kernel itself and the boot partition are not touched.
set -euo pipefail; export LC_ALL=C DEBIAN_FRONTEND=noninteractive
version=v1.4
project=https://github.com/archisman-panigrahi/scarlet-velvetOS-camera
files=${SCARLET_CAMERA_FILES:-$project/releases/download/$version}
replaced="libcamera-ipa libcamera-tools libcamera-v4l2 gstreamer1.0-libcamera libspa-0.2-libcamera"

die() { echo; echo "Stopped: $*" >&2; exit 1; }
get() { curl -fsSL --retry 3 -o "$tmp/$1" "$files/${1//+/%2B}" || die "could not download $1"; }
installed() { [ "$(dpkg-query -W -f '${db:Status-Status}' "$1" 2>/dev/null)" = installed ]; }

uninstall() {
  local d k p v want=()
  for d in /lib/modules/*/updates/scarlet-camera; do
    [ -d "$d" ] || continue
    k=${d#/lib/modules/}; k=${k%%/*}
    rm -r "$d"; depmod "$k"
  done
  rm -f /etc/modprobe.d/scarlet-camera.conf
  # First, because it needs the patched packages: apt would remove it with them, but keep its settings.
  case $(dpkg-query -W -f '${db:Status-Status}' vt-camera-desktop 2>/dev/null) in
    installed|config-files) apt-get -y purge vt-camera-desktop ;;
  esac
  apt-get update
  apt-mark unhold $replaced $lib >/dev/null
  for p in $replaced $lib; do
    installed "$p" || continue
    v=$(apt-cache madison "$p" | awk '$3 !~ /scarlet|~bpo/ { print $3; exit }')
    [ -n "$v" ] || die "Debian's version of $p was not found"
    want+=("$p=$v")
  done
  [ ${#want[@]} = 0 ] || apt-get -y --allow-downgrades install "${want[@]}"
  echo; echo "Removed. Restart the tablet."
}

main() {
  local kernel release debs="" drivers="" gone f
  [ "$(id -u)" = 0 ] || die "run this with sudo."
  grep -aq google,scarlet /proc/device-tree/compatible 2>/dev/null || die "this is not a scarlet tablet."
  kernel=$(uname -r) release=$(. /etc/os-release; echo "${VERSION_CODENAME:-}")
  case $release in
    trixie) lib=libcamera0.4 debs="libcamera-debs-0.4.0-7+scarlet2.tar.gz vt-camera-desktop-1.4-trixie.tar.gz" ;;
    forky) lib=libcamera0.8 debs="libcamera-debs-0.8.0-4+scarlet1.tar.gz vt-camera-desktop-1.4-forky.tar.gz" ;;
    *) die "there are packages for Debian 13 (trixie) and 14 (forky) only, not for \"$release\"." ;;
  esac
  [ "${1:-}" != uninstall ] || { uninstall; return; }

  tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT; chmod 755 "$tmp"
  echo "== Downloading"
  get SHA256SUMS
  case $(modinfo -n ov5695 2>/dev/null) in
    */kernel/*|*builtin*) echo "Kernel $kernel already has the camera drivers." ;;
    *) drivers=scarlet-camera-modules-$kernel.tar.gz
       grep -qF "  $drivers" "$tmp/SHA256SUMS" || die "there are no ready-made drivers for your kernel $kernel.
Nothing was changed. To build them, see $project#build-the-files-yourself" ;;
  esac
  for f in $drivers $debs; do
    get "$f"
    grep -F "  $f" "$tmp/SHA256SUMS" | (cd "$tmp" && sha256sum -c --quiet -) || die "$f is damaged; try again."
    tar -xzf "$tmp/$f" -C "$tmp" --no-same-owner
  done

  echo "== Checking the packages"
  apt-get update
  set -- --allow-change-held-packages -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold
  # On Debian 13 a newer libcamera can only come from backports; it has to make room.
  [ "$release" != trixie ] || set -- "$@" --allow-downgrades
  set -- "$@" install "$tmp"/libcamera-debs-*/*.deb "$tmp"/vt-camera-desktop-*/*.deb gnome-snapshot
  apt-get -y -s "$@" > "$tmp/plan" 2>&1 || { tail -20 "$tmp/plan"; die "the packages do not fit your system. Nothing was changed."; }
  gone=$(awk '$1 == "Remv" && $2 != "scarlet-camera-desktop" { print $2 }' "$tmp/plan")
  [ -z "$gone" ] || die "apt would remove other packages: $gone. Nothing was changed."

  if [ -n "$drivers" ]; then
    echo "== Installing the drivers"
    "$tmp/${drivers%.tar.gz}/install.sh" > "$tmp/log" || { cat "$tmp/log"; die "the drivers were not installed."; }
  fi
  echo "== Installing the packages"
  apt-get -y "$@"
  # settings files of the old package name
  [ "$(dpkg-query -W -f '${db:Status-Status}' scarlet-camera-desktop 2>/dev/null)" != config-files ] || dpkg --purge scarlet-camera-desktop
  # Without this, "apt upgrade" would take the unpatched libcamera from backports.
  [ "$release" != trixie ] || apt-mark hold $replaced $lib >/dev/null
  echo; echo "Done. Restart the tablet, then open Snapshot (the app is also called Camera)."
}

main "$@"
