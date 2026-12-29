#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Install the scarlet camera modules on the tablet. usage: sudo ./install.sh [uninstall]
# Adds files only; the kernel itself, the boot partition and the initramfs are not touched.
set -euo pipefail; export LC_ALL=C
cd "$(dirname "$0")"
[ "$(id -u)" = 0 ] || { echo "Run with sudo."; exit 1; }
kver=$(cat kernel-release) dir=/lib/modules/$(cat kernel-release)/updates/scarlet-camera
conf=/etc/modprobe.d/scarlet-camera.conf
if [ "${1:-}" = uninstall ]; then
  rm -rf "/lib/modules/${kver:?}/updates/scarlet-camera"; rm -f "$conf"; depmod "$kver"
  echo "Removed. The cameras are gone after the next reboot."; exit 0
fi
grep -q google,scarlet /proc/device-tree/compatible || { echo "This is not a scarlet tablet."; exit 1; }
[ "$(uname -r)" = "$kver" ] || { echo "These modules are for $kver, but $(uname -r) is running."; exit 1; }
modprobe -a videobuf2-dma-contig videobuf2-vmalloc videobuf2-v4l2 v4l2-fwnode v4l2-async v4l2-cci
missing=$(awk '{ print $3 }' /proc/kallsyms | sort -u | comm -13 - needed-symbols.txt)
[ -z "$missing" ] || { echo "This kernel lacks symbols the modules need:"; echo "$missing"; exit 1; }
install -d "$dir" && install -m 644 ./*.ko "$dir/"
install -m 644 scarlet-camera.conf "$conf"
depmod "$kver"
echo "Installed in $dir. The cameras load at boot; to load them now:"
echo "  sudo modprobe -a phy-rockchip-dphy-rx0 ov5695 ov2685 rockchip-isp1"
