# SPDX-License-Identifier: GPL-2.0-or-later
"""Works in the dark: read the rear sensor's flip registers while libcamera streams. Run as root on the tablet.
fliptest.py showed that 0x3820 bit 3 cleared = mirrored, and 0x3820 bits 4-5 with 0x373d bit 1 set = flipped."""
import fcntl, os, re, subprocess, time
i2c = os.open("/dev/i2c-7", os.O_RDWR); fcntl.ioctl(i2c, 0x0706, 0x36)
def rd(r): os.write(i2c, r.to_bytes(2, "big")); return os.read(i2c, 1)[0]
for size in ("width=1280,height=960", "width=2592,height=1944"):
    p = subprocess.Popen(["cam", "-c", "/base/i2c@ff160000/camera@36", "-C90", "-s", f"role=viewfinder,{size},pixelformat=NV12"],
                         stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
    for _ in range(100):                      # wait until the sensor is powered and streaming
        time.sleep(0.1)
        try:
            if rd(0x0100) & 1: break
        except OSError: pass
    time.sleep(0.5); a, b = rd(0x3820), rd(0x373d); out = p.communicate(timeout=30)[0]
    t = [float(x) for x in re.findall(r"^([\d.]+) \(", out, re.M)]
    mirrored, flipped = not a & 8, a & 0x30 == 0x30 and bool(b & 2)
    print(f"{size}: 0x3820={a:#x} 0x373d={b:#x} mirrored={mirrored} flipped={flipped} => rotated 180: {mirrored and flipped}; {(len(t)-1)/(t[-1]-t[0]):.1f} fps")
