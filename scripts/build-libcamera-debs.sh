#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Build Debian's libcamera packages (arm64) with support for the OV5695 rear camera added.
# usage: scripts/build-libcamera-debs.sh [trixie|forky]      Needs Docker.
#   trixie = Debian 13 (the default), forky = Debian 14, which was still changing in December 2026
# Output: dist/libcamera-debs-<version>.tar.gz
set -euo pipefail; export LC_ALL=C
top=$(cd "$(dirname "$0")/.." && pwd)
release=${1:-trixie}
# version, containers, then the source package: sha256, address, file name
case $release in
  trixie) debian=0.4.0-7 images="libcamera libcamera-deb" lib=libcamera0.4 sources="
4bea748710fdc0dec694e19e0a838f4329da5f8fc851725a8820848cbda46279 https://deb.debian.org/debian/pool/main/libc/libcamera/libcamera_0.4.0-7.dsc libcamera_0.4.0-7.dsc
32a0a2b91f03f16a191b8fbe48fdcf886e8153c367569301bfd1bf70ebb4dcc0 https://deb.debian.org/debian/pool/main/libc/libcamera/libcamera_0.4.0.orig.tar.bz2 libcamera_0.4.0.orig.tar.bz2
e1e1a9a0726cf7e446926ac849018a02f9b497951062e1982be761a039ce6271 https://deb.debian.org/debian/pool/main/libc/libcamera/libcamera_0.4.0-7.debian.tar.xz libcamera_0.4.0-7.debian.tar.xz" ;;
  forky) debian=0.8.0-4 images=forky lib=libcamera0.8 sources="
76015866440275837aeaba4a08b94292b6578053fae3659afb04e607c269e12f https://snapshot.debian.org/file/5a8c0ed3cf4662d3694723639e1bc1b3bc7baf32 libcamera_0.8.0-4.dsc
89a7b743ac8660d9b53f58e4647be1d96c0b572f8a4bb0625806b5673ff493a5 https://snapshot.debian.org/file/0c72b4e109e15e32b014eb5ebe2c657e0a7005ab libcamera_0.8.0.orig.tar.gz
33a4fa55a2db34fb6ea82fb9b615a84d11cc37872c2f186649a896e78e868f86 https://snapshot.debian.org/file/1bee17c0f6728485ca5b891a7537ef72931fb262 libcamera_0.8.0-4.debian.tar.xz" ;;
  *) sed -n '3,6p' "$0"; exit 1 ;;
esac
# The Debian 13 packages refuse to install on any other release: its libc is 2.41, Debian 12 has 2.36 and Debian 14 has 2.44
case $release in trixie) ours=$debian+scarlet2 only="libc6 (>= 2.41~), libc6 (<< 2.42~), " ;; *) ours=$debian+scarlet1 only= ;; esac
maintainer="Archisman Panigrahi <apandada1@gmail.com>"

if [ "${IN_CONTAINER:-}" != yes ]; then
  mkdir -p "$top/build/dl" "$top/dist"; cd "$top/build/dl"
  while read -r sum url file; do
    [ -n "$sum" ] || continue
    [ -f "$file" ] || curl -fsSL -o "$file" "$url"
    echo "$sum  $file" | sha256sum -c --quiet -
  done <<< "$sources"
  for i in $images; do
    docker image inspect scarlet-$i >/dev/null 2>&1 || docker build -t scarlet-$i -f "$top/docker/Dockerfile.$i" "$top/docker"
  done
  exec docker run --rm -u "$(id -u):$(id -g)" -e IN_CONTAINER=yes -e HOME=/tmp -v "$top":/work \
    scarlet-${images##* } /work/scripts/build-libcamera-debs.sh $release
fi

# ---- inside the container ----
mkdir /tmp/deb && cd /tmp/deb
dpkg-source -x "$top/build/dl/libcamera_$debian.dsc" src >/dev/null
cd src
export QUILT_PATCHES=debian/patches
quilt import -P add-ov5695-sensor-helper.patch "$top/patches/libcamera-ov5695-sensor-helper.patch"
quilt push -a -q
DEBFULLNAME=${maintainer% <*} DEBEMAIL=$(expr "$maintainer" : ".*<\(.*\)>") dch -b -v $ours -D $release --force-distribution \
  "Add OV5695 sensor helper (ChromeOS gru-scarlet rear camera). Not an official Debian package."
# Leave out Python, Qt, documentation and the tests; the tablet needs none of them
sed -i 's/-Dpycamera=enabled/-Dpycamera=disabled/; s/-Dqcam=\(enabled\|$(QCAM)\)/-Dqcam=disabled/; s/-Dtest=true/-Dtest=false/' debian/rules
# Only what the tablets need: their own image processor and USB cameras
[ $release = trixie ] || sed -i 's/-Dtest=false/-Dtest=false -Dpipelines=rkisp1,uvcvideo -Dipas=rkisp1/' debian/rules
sed -i '/dh-sequence-python3/d' debian/control
ONLY=$only MAINTAINER=$maintainer python3 - <<'PY'
import os, re
stanzas = re.split(r"\n\n+", open("debian/control").read().strip())
keep = [s for s in stanzas if not re.search(r"^Package: (python3-libcamera|libcamera-doc|libcamera-qcam)$", s, re.M)]
keep[0] = re.sub(r"^Maintainer: (.*)$", lambda m: f"Maintainer: {os.environ['MAINTAINER']}\nXSBC-Original-Maintainer: {m[1]}", keep[0], flags=re.M)
if os.environ["ONLY"]:
    keep[1:] = [re.sub(r"^Depends:\s*", "Depends: " + os.environ["ONLY"], s, flags=re.M) for s in keep[1:]]
open("debian/control", "w").write("\n\n".join(keep) + "\n")
PY
sed -i '/lc-compliance/d' debian/*.install      # a test program that is not built here
rm -f debian/python3-libcamera.* debian/libcamera-doc.* debian/libcamera-qcam.*
log=$top/build/log-libcamera-debs-$release.txt
DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" dpkg-buildpackage -B -d -us -uc -aarm64 \
  -Pcross,nocheck,nodoc,pkg.libcamera.nopython,pkg.libcamera.noqt,pkg.libcamera.nosdl > "$log" 2>&1 || { tail -30 "$log"; exit 1; }
out=/tmp/out/libcamera-debs-$ours; mkdir -p $out
for p in $lib libcamera-ipa libcamera-tools libcamera-v4l2 gstreamer1.0-libcamera; do cp "/tmp/deb/${p}_${ours}_arm64.deb" $out/; done
tar -C /tmp/out -czf "$top/dist/libcamera-debs-$ours.tar.gz" "$(basename $out)"
echo "Done: dist/libcamera-debs-$ours.tar.gz"
