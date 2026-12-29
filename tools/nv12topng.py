# SPDX-License-Identifier: GPL-2.0-or-later
"""Convert one NV12 frame to PNG. usage: nv12topng.py in.nv12 W H out.png"""
import sys
import numpy as np
from PIL import Image
src, w, h, out = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
d = np.fromfile(src, "u1")[: w * h * 3 // 2]
y = d[: w * h].reshape(h, w)
uv = d[w * h:].reshape(h // 2, w // 2, 2).repeat(2, 0).repeat(2, 1)
im = Image.fromarray(np.dstack([y, uv]), "YCbCr").convert("RGB")
a = np.asarray(im)
print("mean RGB", a.mean(axis=(0, 1)).round(1), "Y min/median/max", y.min(), int(np.median(y)), y.max())
im.save(out)
