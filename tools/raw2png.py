# SPDX-License-Identifier: GPL-2.0-or-later
"""Convert a BG10 (16-bit little-endian BGGR) frame to a half-size PNG. usage: raw2png.py in.raw W H out.png"""
import sys
import numpy as np
from PIL import Image
src, w, h, out = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
a = np.fromfile(src, "<u2").reshape(h, w)
print(f"{src}: min {a.min()} max {a.max()} mean {a.mean():.0f}, bits set {int(np.bitwise_or.reduce(a.ravel())):#06x}")
a = a.byteswap() >> 6          # rkisp1 stores the 10 bits left-aligned, high byte first
rgb = np.dstack([a[1::2, 1::2], (a[0::2, 1::2] + a[1::2, 0::2]) // 2, a[0::2, 0::2]])
row = rgb[h // 4]
print("8 bars, RGB at mid-height:", [tuple(int(x) for x in row[int((i + .5) * w / 16)]) for i in range(8)])
print("rows identical:", bool((np.abs(rgb.astype(int) - row).max(axis=(1, 2)) <= 8).mean() > .99))
Image.fromarray((rgb >> 2).astype("uint8")).save(out)
