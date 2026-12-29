# SPDX-License-Identifier: GPL-2.0-or-later
"""Find which ov5695 register settings mirror/flip the image. Run as root on the tablet.
Compares block-averaged raw frames numerically; frames live in /dev/shm and are removed."""
import fcntl, glob, os, subprocess, sys, time
import numpy as np
W, H = int(sys.argv[1]), int(sys.argv[2])
REAR, FRONT = "ov5695 7-0036", "ov2685 7-003c"
OUT = "/dev/shm/fliptest.raw"
def sh(*a): return subprocess.run(a, capture_output=True, text=True)
M = next(m for m in glob.glob("/dev/media*") if "driver          rkisp1" in sh("media-ctl", "-d", m, "-p").stdout)
def mc(*a):
    r = sh("media-ctl", "-d", M, *a)
    if r.returncode: print("media-ctl", a, r.stdout, r.stderr)
    return r.stdout.strip()
F = f"SBGGR10_1X10/{W}x{H}"; C = f"crop:(0,0)/{W}x{H}"
mc("-l", f"'{FRONT}':0->'rkisp1_csi':0[0]"); mc("-l", f"'{REAR}':0->'rkisp1_csi':0[1]")
mc("-l", "'rkisp1_isp':2->'rkisp1_resizer_selfpath':0[0]"); mc("-l", "'rkisp1_isp':2->'rkisp1_resizer_mainpath':0[1]")
for p in (f"'{REAR}':0[fmt:{F}]", f"'rkisp1_csi':0[fmt:{F}]", f"'rkisp1_isp':0[fmt:{F} {C}]", f"'rkisp1_isp':2[fmt:{F} {C}]",
          f"'rkisp1_resizer_mainpath':0[fmt:{F} {C}]", f"'rkisp1_resizer_mainpath':1[fmt:{F}]"): mc("-V", p)
V, SD = mc("-e", "rkisp1_mainpath"), mc("-e", REAR)
sh("v4l2-ctl", "-d", V, f"--set-fmt-video=width={W},height={H},pixelformat=BG10")
sh("v4l2-ctl", "-d", SD, "-c", "analogue_gain=248", "-c", "exposure=1000")
i2c = os.open("/dev/i2c-7", os.O_RDWR); fcntl.ioctl(i2c, 0x0706, 0x36)
def rd(r): os.write(i2c, r.to_bytes(2, "big")); return os.read(i2c, 1)[0]
def wr(r, v): os.write(i2c, r.to_bytes(2, "big") + bytes([v]))
def grab(regs, n=8):
    p = subprocess.Popen(["v4l2-ctl", "-d", V, "--stream-mmap=4", "--stream-skip=25", f"--stream-count={n}", f"--stream-to={OUT}"],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(0.4); before = {r: rd(r) for r in (0x3820, 0x3821, 0x373d, 0x3811, 0x3813)}
    for r, fn in regs: wr(r, fn(rd(r)))
    p.wait(20)
    a = np.fromfile(OUT, "<u2").byteswap() >> 6
    a = a[: len(a) // (W * H) * W * H].reshape(-1, H, W).mean(0); os.remove(OUT)
    ph = [a[y::2, x::2] for y in (0, 1) for x in (0, 1)]
    k = 18; g = [p[: p.shape[0] // k * k, : p.shape[1] // k * k] for p in ph]
    return before, [q.reshape(q.shape[0] // k, k, q.shape[1] // k, k).mean((1, 3)) for q in g]
base_regs, base = grab([])
print("regs", {hex(k): hex(v) for k, v in base_regs.items()}, "phase means", [round(float(b.mean()), 1) for b in base], "contrast", round(float(base[1].std()), 2))
T = {"none": lambda m: m, "hflip": lambda m: m[:, ::-1], "vflip": lambda m: m[::-1], "rot180": lambda m: m[::-1, ::-1]}
cc = lambda a, b: float(np.corrcoef(a.ravel(), b.ravel())[0, 1])
tests = {
    "repeat": [],
    "3820^08": [(0x3820, lambda v: v ^ 0x08)],
    "3820|30": [(0x3820, lambda v: v | 0x30)],
    "3820|30,373d|02": [(0x3820, lambda v: v | 0x30), (0x373d, lambda v: v | 2)],
    "both": [(0x3820, lambda v: (v ^ 0x08) | 0x30), (0x373d, lambda v: v | 2)],
    "3820|06": [(0x3820, lambda v: v | 0x06)],
    "3821|06": [(0x3821, lambda v: v | 0x06)],
}
for name, regs in tests.items():
    _, g = grab(regs)
    c = {t: round(cc(f(base[1]), g[1]), 3) for t, f in T.items()}
    best = max(c, key=c.get)
    # does each Bayer position still hold the same colour?
    order = [round(cc(T[best](base[i]), g[i]), 3) for i in range(4)]
    print(f"{name:16} {best:7} {c} phase means {[round(float(x.mean()), 1) for x in g]} per-phase {order}")
