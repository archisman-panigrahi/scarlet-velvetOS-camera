#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Take a photo on the tablet without a camera app. usage: photo.sh front|rear [file.ppm]
case $1 in
  front) cam=camera@3c size=width=1600,height=1200 ;;
  rear)  cam=camera@36 size=width=2592,height=1944 ;;
  *) sed -n 3p "$0"; exit 1 ;;
esac
out=${2:-$1-$(date +%Y%m%d-%H%M%S).ppm}
tmp=$(mktemp -d) && trap 'rm -r "${tmp:?}"' EXIT
# 60 frames let exposure and white balance settle; the last one is kept
LIBCAMERA_LOG_LEVELS='*:FATAL' timeout 60 cam -c "/base/i2c@ff160000/$cam" -C60 -s role=still,$size,pixelformat=NV12 \
  --file="$tmp/frames" >/dev/null || { echo "Capture failed. Is another app using the camera?"; exit 1; }
python3 -I - "$tmp/frames" ${size//[a-z=]/} "$out" <<'PY'
import sys
src, (w, h), out = sys.argv[1], map(int, sys.argv[2].split(",")), sys.argv[3]
n = w * h * 3 // 2
with open(src, "rb") as f:
    f.seek(-n, 2); d = f.read(n)
clamp = bytes([0] * 512 + list(range(256)) + [255] * 512)
rgb = bytearray(w * h * 3)
for y in range(h):
    row = d[y * w:(y + 1) * w]; uv = d[w * h + (y // 2) * w:][:w]
    for x in range(w):
        c = row[x] + 512; u = uv[x & ~1] - 128; v = uv[x | 1] - 128; i = (y * w + x) * 3
        rgb[i] = clamp[c + (359 * v >> 8)]; rgb[i + 1] = clamp[c - (88 * u + 183 * v >> 8)]; rgb[i + 2] = clamp[c + (454 * u >> 8)]
with open(out, "wb") as f: f.write(b"P6 %d %d 255\n" % (w, h) + rgb)
print(out)
PY
