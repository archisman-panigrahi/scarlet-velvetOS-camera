#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Build libpw-v4l2.so for the tablet (arm64) on a PC. Needs Docker. Output: dist/telegram-camera.tar.gz
# The code is from PipeWire 1.6.12, but it also works with PipeWire 1.4.2 of Debian 13.
set -euo pipefail; export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd) top=$(cd "$(dirname "$0")/.." && pwd)
tar=pipewire_1.6.12.orig.tar.gz

if [ "${IN_CONTAINER:-}" != yes ]; then
  mkdir -p "$top/build/dl" "$top/dist"
  [ -f "$top/build/dl/$tar" ] || curl -fsSL -o "$top/build/dl/$tar" https://snapshot.debian.org/file/8c567c19f05866a918af6215afb09b1bc26dcd09
  echo "e6d93bbed347c5e341992cc1066b02fddd47965f9ccf121b52b718f2c31df0ad  $top/build/dl/$tar" | sha256sum -c --quiet -
  exec docker run --rm --platform linux/amd64 -e IN_CONTAINER=yes -e OWNER="$(id -u):$(id -g)" -v "$top":/work debian:trixie-slim /work/telegram/build.sh
fi

# ---- inside the container ----
export DEBIAN_FRONTEND=noninteractive
dpkg --add-architecture arm64
{ apt-get update && apt-get -y install --no-install-recommends gcc-aarch64-linux-gnu libc6-dev-arm64-cross patch; } > /tmp/apt.log 2>&1 \
  || { tail -20 /tmp/apt.log; exit 1; }
mkdir -p /tmp/lib /tmp/src /tmp/out/telegram-camera
(cd /tmp/lib && apt-get download libpipewire-0.3-0t64:arm64 > /dev/null 2>&1 && dpkg-deb -x ./*.deb .)
cd /tmp/src
tar -xf "$top/build/dl/$tar" --strip-components=1
patch -s -p1 < "$here/pipewire-v4l2-rotation.patch"
cp "$here/turn-frame.h" pipewire-v4l2/src/
sed 's/@PIPEWIRE_VERSION_MAJOR@/1/; s/@PIPEWIRE_VERSION_MINOR@/6/; s/@PIPEWIRE_VERSION_MICRO@/12/; s/@PIPEWIRE_API_VERSION@/"0.3"/' \
  src/pipewire/version.h.in > src/pipewire/version.h
echo '#define PACKAGE_VERSION "1.6.12"' > config.h
out=/tmp/out/telegram-camera
# The options about file sizes are PipeWire's own: the library has to offer both open() and open64()
aarch64-linux-gnu-gcc -shared -fPIC -O3 -Wall -D_GNU_SOURCE -D_REENTRANT -fvisibility=hidden \
  -U_FILE_OFFSET_BITS -D_FILE_OFFSET_BITS=32 -D_LARGEFILE64_SOURCE -U_TIME_BITS -I. -Isrc -Ispa/include \
  pipewire-v4l2/src/pipewire-v4l2.c pipewire-v4l2/src/v4l2-func.c -o $out/libpw-v4l2.so \
  /tmp/lib/usr/lib/aarch64-linux-gnu/libpipewire-0.3.so.0 -Wl,--allow-shlib-undefined
aarch64-linux-gnu-strip $out/libpw-v4l2.so
cp "$here/install.sh" "$here/README.md" "$top/LICENSES/MIT.txt" $out/
tar -C /tmp/out -czf "$top/dist/telegram-camera.tar.gz" telegram-camera
chown "$OWNER" "$top/dist/telegram-camera.tar.gz"
echo "Done: dist/telegram-camera.tar.gz"
