#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Build the scarlet camera drivers as add-on modules for an existing velvetOS kernel.
# usage: scripts/build-modules.sh <kernel release> <config of that kernel>
#   e.g. scripts/build-modules.sh 6.12.12-stb-cbg+ config-6.12.12-stb-cbg+
# <kernel release> is "uname -r" on the tablet, the config is /boot/config-<kernel release> there.
# Needs Docker. Output: dist/scarlet-camera-modules-<kernel release>.tar.gz
set -euo pipefail; export LC_ALL=C
top=$(cd "$(dirname "$0")/.." && pwd)

if [ "${IN_CONTAINER:-}" != yes ]; then
  [ $# = 2 ] || { sed -n '3,7p' "$0"; exit 1; }
  kver=$1 base=${1%%-*} work=$top/build/modules-$1
  mkdir -p "$work" "$top/dist" "$top/build/dl"
  cp "$2" "$work/config"
  tar=linux-$base.tar.xz
  url=https://cdn.kernel.org/pub/linux/kernel/v${base%%.*}.x
  if [ ! -f "$top/build/dl/$tar" ]; then
    curl -fL --progress-bar -o "$top/build/dl/$tar.part" "$url/$tar"
    want=$(curl -fsSL "$url/sha256sums.asc" | awk -v f="$tar" '$2 == f { print $1 }')
    echo "$want  $top/build/dl/$tar.part" | sha256sum -c --quiet -
    mv "$top/build/dl/$tar.part" "$top/build/dl/$tar"
  fi
  docker image inspect scarlet-kbuild >/dev/null 2>&1 || docker build -t scarlet-kbuild "$top/docker"
  exec docker run --rm -u "$(id -u):$(id -g)" -e IN_CONTAINER=yes -e HOME=/tmp -v "$top":/work -w /work \
    scarlet-kbuild scripts/build-modules.sh "$kver" "$tar"
fi

# ---- inside the container ----
kver=$1 work=$top/build/modules-$1 src=$top/build/src/${2%.tar.xz}
patched=$(sed -n 's,^+++ b/,,p' "$top"/patches/linux/*.patch | sort -u)
if [ ! -e "$src/.pristine/done" ]; then            # unpack once, keep originals of the patched files
  mkdir -p "$src" && tar -xf "$top/build/dl/$2" -C "$src" --strip-components=1
  mkdir -p "$src/.pristine" && touch "$src/.pristine/done"
fi
cd "$src"
for f in $patched; do [ -e ".pristine/$f" ] || cp --parents "$f" .pristine/; done
cp -r .pristine/. ./
for p in "$top"/patches/linux/*.patch; do echo "patch: $(basename "$p")"; patch -s -p1 < "$p"; done
export ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- KBUILD_BUILD_USER=scarlet KBUILD_BUILD_HOST=camera
# velvetOS release names end in "+", which a tarball build does not add by itself
case $kver in *+) export LOCALVERSION=+ ;; *) export LOCALVERSION= ;; esac
cp "$work/config" .config
make -s olddefconfig && cp .config before
scripts/config -m VIDEO_ROCKCHIP_ISP1 -m PHY_ROCKCHIP_DPHY_RX0 -m VIDEO_OV5695 -m VIDEO_OV2685
make -s olddefconfig
echo "== config changes"; diff before .config | grep '^[<>]' || true
make -s -j"$(nproc)" modules_prepare
got=$(make -s kernelrelease)
[ "$got" = "$kver" ] || { echo "Built for $got, wanted $kver"; exit 1; }
# These kernels use no symbol versions, so unresolved symbols are only warnings here;
# the install script checks them against the running kernel.
cp -r "$top/modules/scarlet_camera_props" /tmp/props
# Newer kernels (7.3) have a helper module for image processors. Bring it along if the kernel was built without it.
helper=()
if grep -q '^CONFIG_V4L2_ISP=m' .config && ! grep -q '^CONFIG_V4L2_ISP=' before; then helper=(drivers/media/v4l2-core); fi
pids=()
for d in drivers/media/platform/rockchip/rkisp1 drivers/phy/rockchip drivers/media/i2c /tmp/props "${helper[@]}"; do
  make -j4 KBUILD_MODPOST_WARN=1 M=$d modules > "$work/log-$(basename $d).txt" 2>&1 & pids+=($!)
done
for p in "${pids[@]}"; do wait "$p" || { grep -h -A5 'error' "$work"/log-*.txt; exit 1; }; done
grep -h -B1 -A6 'ov5695.c.*warning\|scarlet_camera_props.c.*warning' "$work"/log-*.txt || true
out=/tmp/out/scarlet-camera-modules-$kver; mkdir -p $out
cp drivers/media/platform/rockchip/rkisp1/rockchip-isp1.ko drivers/phy/rockchip/phy-rockchip-dphy-rx0.ko \
   drivers/media/i2c/ov5695.ko drivers/media/i2c/ov2685.ko /tmp/props/scarlet_camera_props.ko $out/
[ ${#helper[@]} = 0 ] || cp drivers/media/v4l2-core/v4l2-isp.ko $out/
for m in $out/*.ko; do aarch64-linux-gnu-strip --strip-debug "$m"; done
# What the kernel itself has to provide: everything needed, except what these modules give each other
aarch64-linux-gnu-nm $out/*.ko | sed -n 's/.* __ksymtab_//p' | sort -u > /tmp/own-symbols
aarch64-linux-gnu-nm -u $out/*.ko | awk '$1 == "U" { print $2 }' | sort -u | comm -23 - /tmp/own-symbols > $out/needed-symbols.txt
echo "$kver" > $out/kernel-release
cp "$top/tablet/scarlet-camera.conf" "$top/tablet/install.sh" "$top/LICENSE" $out/
tar -C /tmp/out -czf "$top/dist/scarlet-camera-modules-$kver.tar.gz" "$(basename $out)"
ls -l $out; echo "Done: dist/scarlet-camera-modules-$kver.tar.gz"
