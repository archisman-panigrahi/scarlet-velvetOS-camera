#!/bin/bash
# Build the two desktop packages (arm64, Debian 13):
#   libspa-0.2-libcamera    PipeWire's camera plugin, patched to follow the way the tablet is held
#   scarlet-camera-desktop  browser and photo settings, and the program that reads the orientation sensor
# usage: scripts/build-desktop-debs.sh      Needs Docker.
# Output: dist/scarlet-camera-desktop-<version>.tar.gz
set -euo pipefail; export LC_ALL=C
top=$(cd "$(dirname "$0")/.." && pwd)
debian=1.4.2-1 ours=1.4.2-1+scarlet1 desktop=1.0

if [ "${IN_CONTAINER:-}" != yes ]; then
  mkdir -p "$top/build/dl" "$top/dist"; cd "$top/build/dl"
  url=https://deb.debian.org/debian/pool/main/p/pipewire
  # Checksums of Debian's packages, trixie, December 2026
  while read -r sum file; do
    [ -f "$file" ] || curl -fsSL -o "$file" "$url/$file"
    echo "$sum  $file" | sha256sum -c --quiet -
  done <<SUMS
aa9098001e1bc2f7742140727e19bcd57812b686840923afda2be6c227b88bf0 pipewire_1.4.2.orig.tar.bz2
ea924c5c3fd5a194bd574875c2fb48aeccdc1de7184caf2331a90bf60d991c87 libspa-0.2-libcamera_1.4.2-1_arm64.deb
SUMS
  for i in libcamera pipewire; do
    docker image inspect scarlet-$i >/dev/null 2>&1 || docker build -t scarlet-$i -f "$top/docker/Dockerfile.$i" "$top/docker"
  done
  exec docker run --rm -u "$(id -u):$(id -g)" -e IN_CONTAINER=yes -e HOME=/tmp -v "$top":/work \
    scarlet-pipewire /work/scripts/build-desktop-debs.sh
fi

# ---- inside the container ----
log=$top/build/log-desktop-debs.txt out=/tmp/out/scarlet-camera-desktop-$desktop
mkdir -p /tmp/src $out; cd /tmp/src
tar -xjf "$top/build/dl/pipewire_1.4.2.orig.tar.bz2" --strip-components=1
patch -p1 < "$top/patches/pipewire-1.4.2-libcamera-follow-device-rotation.patch"
cat > /tmp/cross.ini <<INI
[binaries]
c = 'aarch64-linux-gnu-gcc'
cpp = 'aarch64-linux-gnu-g++'
strip = 'aarch64-linux-gnu-strip'
pkg-config = 'aarch64-linux-gnu-pkg-config'
[host_machine]
system = 'linux'
cpu_family = 'aarch64'
cpu = 'aarch64'
endian = 'little'
INI
{ meson setup b --cross-file /tmp/cross.ini --buildtype=debugoptimized -Dauto_features=disabled -Dlibcamera=enabled \
    -Dsession-managers=[] -Dspa-plugins=enabled && ninja -C b spa/plugins/libcamera/libspa-libcamera.so; } > "$log" 2>&1 \
  || { tail -30 "$log"; exit 1; }

# Debian's own package with only the plugin file exchanged
dpkg-deb -R "$top/build/dl/libspa-0.2-libcamera_${debian}_arm64.deb" /tmp/spa
so=$(find /tmp/spa -name libspa-libcamera.so)
aarch64-linux-gnu-strip --strip-unneeded -o "$so" b/spa/plugins/libcamera/libspa-libcamera.so
sed -i "s/^Version: .*/Version: $ours/" /tmp/spa/DEBIAN/control
( cd /tmp/spa && find usr -type f -print0 | sort -z | xargs -0 md5sum > DEBIAN/md5sums )
dpkg-deb --root-owner-group -b /tmp/spa "$out/libspa-0.2-libcamera_${ours}_arm64.deb" >/dev/null

p=/tmp/desktop f=$top/tablet/desktop
install -Dm755 $f/scarlet-camera-rotation $p/usr/bin/scarlet-camera-rotation
install -Dm644 $f/scarlet-camera-rotation.desktop $p/etc/xdg/autostart/scarlet-camera-rotation.desktop
install -Dm644 $f/firefox.js $p/etc/firefox-esr/scarlet-camera.js
install -Dm644 $f/chromium $p/etc/chromium.d/scarlet-camera
install -Dm644 $f/environment.conf $p/etc/environment.d/60-scarlet-camera.conf
install -Dm644 $f/xsession $p/etc/X11/Xsession.d/60scarlet-camera
mkdir -p $p/DEBIAN
cat > $p/DEBIAN/control <<CTL
Package: scarlet-camera-desktop
Version: $desktop
Architecture: all
Maintainer: Local build <root@localhost>
Section: video
Priority: optional
Depends: python3-gi, gir1.2-glib-2.0, iio-sensor-proxy, pipewire, wireplumber, libspa-0.2-libcamera (>= $ours), xdg-desktop-portal
Description: Desktop settings for the cameras of ChromeOS gru-scarlet tablets
 Turns on PipeWire cameras in Firefox ESR and Chromium, avoids a crash when
 camera apps save a photo, and keeps camera pictures upright however the tablet is held, using its orientation sensor.
CTL
( cd $p && find etc -type f | sed 's|^|/|' | sort > DEBIAN/conffiles && find usr etc -type f -print0 | sort -z | xargs -0 md5sum > DEBIAN/md5sums )
dpkg-deb --root-owner-group -b $p "$out/scarlet-camera-desktop_${desktop}_all.deb" >/dev/null
tar -C /tmp/out -czf "$top/dist/$(basename $out).tar.gz" "$(basename $out)"
echo "Done: dist/$(basename $out).tar.gz"
