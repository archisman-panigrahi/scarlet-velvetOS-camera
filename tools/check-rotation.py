# SPDX-License-Identifier: GPL-2.0-or-later
"""Check on the tablet (as root) that flips work and libcamera delivers an upright rear picture.
Compares block averages of raw and processed frames; nothing is kept."""
import glob, os, subprocess, sys
import numpy as np
W, H = int(sys.argv[1]), int(sys.argv[2])
REAR, FRONT, RAW, NV = "ov5695 7-0036", "ov2685 7-003c", "/dev/shm/rot.raw", "/dev/shm/rot.nv12"
def sh(*a): return subprocess.run(a, capture_output=True, text=True)
M = next(m for m in glob.glob("/dev/media*") if "driver          rkisp1" in sh("media-ctl", "-d", m, "-p").stdout)
mc = lambda *a: sh("media-ctl", "-d", M, *a).stdout.strip()
def blocks(a, n=(27, 36)):
    k, l = a.shape[0] // n[0], a.shape[1] // n[1]
    return a[: k * n[0], : l * n[1]].reshape(n[0], k, n[1], l).mean((1, 3))
def raw(flip):
    F, C = f"SBGGR10_1X10/{W}x{H}", f"crop:(0,0)/{W}x{H}"
    mc("-l", f"'{FRONT}':0->'rkisp1_csi':0[0]"); mc("-l", f"'{REAR}':0->'rkisp1_csi':0[1]")
    mc("-l", "'rkisp1_isp':2->'rkisp1_resizer_selfpath':0[0]"); mc("-l", "'rkisp1_isp':2->'rkisp1_resizer_mainpath':0[1]")
    for p in (f"'{REAR}':0[fmt:{F}]", f"'rkisp1_csi':0[fmt:{F}]", f"'rkisp1_isp':0[fmt:{F} {C}]", f"'rkisp1_isp':2[fmt:{F} {C}]",
              f"'rkisp1_resizer_mainpath':0[fmt:{F} {C}]", f"'rkisp1_resizer_mainpath':1[fmt:{F}]"): mc("-V", p)
    V, SD = mc("-e", "rkisp1_mainpath"), mc("-e", REAR)
    lim = [l for l in sh("v4l2-ctl", "-d", SD, "-l").stdout.splitlines() if " exposure " in l][0]
    top = int(lim.split("max=")[1].split()[0])
    sh("v4l2-ctl", "-d", SD, "-c", f"analogue_gain=248,exposure={top},horizontal_flip={flip},vertical_flip={flip}")
    sh("v4l2-ctl", "-d", V, f"--set-fmt-video=width={W},height={H},pixelformat=BG10")
    sh("timeout", "20", "v4l2-ctl", "-d", V, "--stream-mmap=4", "--stream-skip=10", "--stream-count=8", f"--stream-to={RAW}")
    a = np.fromfile(RAW, "<u2").byteswap() >> 6; os.remove(RAW)
    a = a.reshape(-1, H, W).mean(0)
    return top, [blocks(a[y::2, x::2]) for y in (0, 1) for x in (0, 1)]
cc = lambda a, b: round(float(np.corrcoef(a.ravel(), b.ravel())[0, 1]), 3)
r180 = lambda m: m[::-1, ::-1]
top, a = raw(0); _, b = raw(1); sh("v4l2-ctl", "-d", mc("-e", REAR), "-c", "horizontal_flip=0,vertical_flip=0")
print(f"{W}x{H}: exposure limit {top} lines = {top * 2960 / 180e6 * 1000:.1f} ms, scene contrast {a[1].std():.1f}")
print("  flip controls: same", cc(a[1], b[1]), "rotated", cc(r180(a[1]), b[1]), "| per colour", [cc(r180(x), y) for x, y in zip(a, b)])
r = sh("cam", "-c", "/base/i2c@ff160000/camera@36", "-C45", "-s", f"role=viewfinder,width={W//32*32 if W<2000 else W},height={H//8*8},pixelformat=NV12", "--metadata", f"--file={NV}")
cfg = [l for l in r.stderr.splitlines() if "configuring" in l][0].split("(0) ")[1].split("-")[0]; w, h = map(int, cfg.split("x"))
n = w * h * 3 // 2; size = os.path.getsize(NV)
with open(NV, "rb") as f: f.seek(size - n); y = np.frombuffer(f.read(w * h), "u1").reshape(h, w).astype(float)
os.remove(NV); y = blocks(y)
exp = [l.split("= ")[1] for l in r.stdout.splitlines() if "ExposureTime" in l][-1]
fps = [l.split("(")[1].split()[0] for l in r.stdout.splitlines() if "fps" in l][-1]
print(f"  libcamera {cfg}: as mounted {cc(a[1], y)}, rotated upright {cc(r180(a[1]), y)} | {fps} fps, exposure {int(exp)/1000:.1f} ms")
