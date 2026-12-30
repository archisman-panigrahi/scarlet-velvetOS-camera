#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Build the two desktop packages (arm64):
#   libspa-0.2-libcamera    PipeWire's camera plugin, patched to follow the way the tablet is held
#   vt-camera-desktop  browser and photo settings, and the program that reads the orientation sensor
# usage: scripts/build-desktop-debs.sh [trixie|forky]      Needs Docker.
#   trixie = Debian 13 (the default), forky = Debian 14, which was still changing in December 2026
# Output: dist/vt-camera-desktop-<version>-<release>.tar.gz
set -euo pipefail; export LC_ALL=C
top=$(cd "$(dirname "$0")/.." && pwd)
release=${1:-trixie} desktop=1.4 maintainer="Archisman Panigrahi <apandada1@gmail.com>"
# version, containers, then the files needed: sha256, address, file name
case $release in
  trixie) debian=1.4.2-1 images="libcamera pipewire" sources="
2c9fd6e1c5507a5fd063ea97ae5b2d4a28910a4c8a5a6d97923cc5ab5204fd81 https://deb.debian.org/debian/pool/main/p/pipewire/pipewire_1.4.2-1.debian.tar.xz pipewire_1.4.2-1.debian.tar.xz
aa9098001e1bc2f7742140727e19bcd57812b686840923afda2be6c227b88bf0 https://deb.debian.org/debian/pool/main/p/pipewire/pipewire_1.4.2.orig.tar.bz2 pipewire_1.4.2.orig.tar.bz2
ea924c5c3fd5a194bd574875c2fb48aeccdc1de7184caf2331a90bf60d991c87 https://deb.debian.org/debian/pool/main/p/pipewire/libspa-0.2-libcamera_1.4.2-1_arm64.deb libspa-0.2-libcamera_1.4.2-1_arm64.deb" ;;
  forky) debian=1.6.12-1+b2 images=forky sources="
a18dc050fca9440ea3b437d888e1a89c06516b90a398a1ad22fefbe66c3c7e7a https://snapshot.debian.org/file/b2a83f7832bdb5dc0f9d8a34c03b17e06fff316e pipewire_1.6.12-1.debian.tar.xz
e6d93bbed347c5e341992cc1066b02fddd47965f9ccf121b52b718f2c31df0ad https://snapshot.debian.org/file/8c567c19f05866a918af6215afb09b1bc26dcd09 pipewire_1.6.12.orig.tar.gz
e3cd0dcc5b5e0b8e9de93c1bd3df90cf714f48d03c66fb1e53c9fc5bf7791ed0 https://snapshot.debian.org/file/819a9601202135ec8ca0eb7dec400ca07becc4a6 libspa-0.2-libcamera_1.6.12-1+b2_arm64.deb" ;;
  *) sed -n '3,8p' "$0"; exit 1 ;;
esac
upstream=${debian%-*}
case $release in
  # Only for Debian 13 (libc 2.41). Its PipeWire may still get updates; the plugin fits all of 1.4.2.
  trixie) ours=$debian+scarlet3 only="libc6 (>= 2.41~), libc6 (<< 2.42~), " modules="libspa-0.2-modules (>= $debian), libspa-0.2-modules (<< 1.4.3~)"
    needs="libcamera-ipa (>= 0.4.0-7+scarlet), libspa-0.2-libcamera (>= $debian+scarlet)" ;;
  *) ours=$debian+scarlet2 only= modules="libspa-0.2-modules (= $debian)" needs=libspa-0.2-libcamera ;;
esac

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
    scarlet-${images##* } /work/scripts/build-desktop-debs.sh $release
fi

# ---- inside the container ----
log=$top/build/log-desktop-debs-$release.txt out=/tmp/out/vt-camera-desktop-$desktop-$release
mkdir -p /tmp/src $out; cd /tmp/src
tar -xf "$top"/build/dl/pipewire_$upstream.orig.tar.* --strip-components=1
# Debian's own patches first; one of them fixes a security problem
tar -xf "$top/build/dl/pipewire_$upstream-1.debian.tar.xz"
while read -r p; do case $p in ''|'#'*) ;; *) patch -s -p1 < "debian/patches/${p%% *}" ;; esac; done < debian/patches/series
"$top/patches/pipewire/apply.sh" .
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
sed -i "s/^Version: .*/Version: $ours/; s/^Maintainer: \(.*\)/Maintainer: $maintainer\nOriginal-Maintainer: \1/
  s/^Depends: /Depends: $only/; s/libspa-0.2-modules (= [^)]*)/$modules/" /tmp/spa/DEBIAN/control
grep -qF "$modules" /tmp/spa/DEBIAN/control || { echo "Unexpected dependencies in Debian's package."; exit 1; }
( cd /tmp/spa && find usr -type f -print0 | sort -z | xargs -0 md5sum > DEBIAN/md5sums )
dpkg-deb --root-owner-group -b /tmp/spa "$out/libspa-0.2-libcamera_${ours}_arm64.deb" >/dev/null

p=/tmp/desktop f=$top/tablet/desktop
install -Dm755 $f/vt-camera-rotation $p/usr/bin/vt-camera-rotation
install -Dm644 $f/vt-camera-rotation.desktop $p/etc/xdg/autostart/vt-camera-rotation.desktop
install -Dm644 $f/firefox.js $p/etc/firefox-esr/vt-camera.js
install -Dm644 $f/chromium $p/etc/chromium.d/vt-camera
install -Dm644 $f/environment.conf $p/etc/environment.d/60-vt-camera.conf
install -Dm644 $f/xsession $p/etc/X11/Xsession.d/60vt-camera
mkdir -p $p/DEBIAN
install -d $p/usr/share/doc/vt-camera-desktop
cat > $p/usr/share/doc/vt-camera-desktop/copyright <<'COPY'
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/

Files: *
Copyright: 2026 Archisman Panigrahi
License: GPL-2.0-or-later
 On Debian systems, the full text of the GNU General Public License version 2
 is in /usr/share/common-licenses/GPL-2.
COPY
cat > $p/DEBIAN/control <<CTL
Package: vt-camera-desktop
Version: $desktop
Architecture: all
Maintainer: $maintainer
Section: video
Priority: optional
Homepage: https://github.com/archisman-panigrahi/scarlet-velvetOS-camera
Depends: ${only}python3-gi, gir1.2-glib-2.0, iio-sensor-proxy, pipewire, wireplumber, $needs, xdg-desktop-portal
Conflicts: scarlet-camera-desktop
Replaces: scarlet-camera-desktop
Description: Desktop settings and picture rotation for tablet cameras
 Turns on PipeWire cameras in Firefox ESR and Chromium, avoids a crash when
 camera apps save a photo, and keeps camera pictures upright however the device is held, using its orientation sensor.
CTL
( cd $p && find etc -type f | sed 's|^|/|' | sort > DEBIAN/conffiles && find usr etc -type f -print0 | sort -z | xargs -0 md5sum > DEBIAN/md5sums )
dpkg-deb --root-owner-group -b $p "$out/vt-camera-desktop_${desktop}_all.deb" >/dev/null
tar -C /tmp/out -czf "$top/dist/$(basename $out).tar.gz" "$(basename $out)"
echo "Done: dist/$(basename $out).tar.gz"
