#!/bin/bash
# Build Debian 13's libcamera packages (arm64) with support for the OV5695 rear camera added.
# usage: scripts/build-libcamera-debs.sh      Needs Docker.
# Output: dist/libcamera-debs-0.4.0-7+scarlet1.tar.gz
set -euo pipefail; export LC_ALL=C
top=$(cd "$(dirname "$0")/.." && pwd)
debian=0.4.0-7 ours=0.4.0-7+scarlet1

if [ "${IN_CONTAINER:-}" != yes ]; then
  mkdir -p "$top/build/dl" "$top/dist"; cd "$top/build/dl"
  url=https://deb.debian.org/debian/pool/main/libc/libcamera
  # Checksums of Debian's source package, trixie, December 2026
  while read -r sum file; do
    [ -f "$file" ] || curl -fsSL -o "$file" "$url/$file"
    echo "$sum  $file" | sha256sum -c --quiet -
  done <<SUMS
4bea748710fdc0dec694e19e0a838f4329da5f8fc851725a8820848cbda46279 libcamera_0.4.0-7.dsc
32a0a2b91f03f16a191b8fbe48fdcf886e8153c367569301bfd1bf70ebb4dcc0 libcamera_0.4.0.orig.tar.bz2
e1e1a9a0726cf7e446926ac849018a02f9b497951062e1982be761a039ce6271 libcamera_0.4.0-7.debian.tar.xz
SUMS
  for i in libcamera libcamera-deb; do
    docker image inspect scarlet-$i >/dev/null 2>&1 || docker build -t scarlet-$i -f "$top/docker/Dockerfile.$i" "$top/docker"
  done
  exec docker run --rm -u "$(id -u):$(id -g)" -e IN_CONTAINER=yes -e HOME=/tmp -v "$top":/work \
    scarlet-libcamera-deb /work/scripts/build-libcamera-debs.sh
fi

# ---- inside the container ----
mkdir /tmp/deb && cd /tmp/deb
dpkg-source -x "$top/build/dl/libcamera_$debian.dsc" src >/dev/null
cd src
export QUILT_PATCHES=debian/patches
quilt import -P add-ov5695-sensor-helper.patch "$top/patches/libcamera-0.4.0-ov5695-sensor-helper.patch"
quilt push -a -q
DEBFULLNAME="Local build" DEBEMAIL=root@localhost dch -b -v $ours -D trixie --force-distribution \
  "Local build: add OV5695 sensor helper (ChromeOS gru-scarlet rear camera)."
# Leave out Python, Qt, documentation and the tests; the tablet needs none of them
sed -i 's/-Dpycamera=enabled/-Dpycamera=disabled/; s/-Dqcam=$(QCAM)/-Dqcam=disabled/; s/-Dtest=true/-Dtest=false/' debian/rules
python3 - <<'PY'
import re
stanzas = re.split(r"\n\n+", open("debian/control").read().strip())
keep = [s for s in stanzas if not re.search(r"^Package: (python3-libcamera|libcamera-doc)$", s, re.M)]
open("debian/control", "w").write("\n\n".join(keep) + "\n")
PY
rm -f debian/python3-libcamera.* debian/libcamera-doc.*
log=$top/build/log-libcamera-debs.txt
DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" dpkg-buildpackage -B -d -us -uc -aarm64 \
  -Pcross,nocheck,nodoc,pkg.libcamera.nopython,pkg.libcamera.noqt,pkg.libcamera.nosdl > "$log" 2>&1 || { tail -30 "$log"; exit 1; }
out=/tmp/out/libcamera-debs-$ours; mkdir -p $out
for p in libcamera0.4 libcamera-ipa libcamera-tools libcamera-v4l2 gstreamer1.0-libcamera; do cp "/tmp/deb/${p}_${ours}_arm64.deb" $out/; done
tar -C /tmp/out -czf "$top/dist/libcamera-debs-$ours.tar.gz" "$(basename $out)"
echo "Done: dist/libcamera-debs-$ours.tar.gz"
