#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Look for parts of the picture that the camera hardware never wrote (seen as short green lines).

usage: check-picture-gaps.py front|rear [format,format...] [WIDTHxHEIGHT ...]     Run on the tablet.
Takes a few frames per format and size through PipeWire and counts all-zero 16-byte blocks. The pictures are only
looked at in memory. Exits with 1 if there are gaps. Needs gstreamer1.0-pipewire and python3-gst-1.0.
"""
import sys
import gi
gi.require_version("Gst", "1.0")
gi.require_version("GstVideo", "1.0")
from gi.repository import Gst, GstVideo

SIZES = ("1600x1200 1400x1050 1600x900 1280x1080 1536x864 1280x1024 1440x900 1366x768 1360x768 1280x800 1152x864 1280x720 "
         "1024x768 1024x600 1024x576 960x640 960x540 854x480 768x480 800x600 720x576 720x480 640x480 640x360 480x320 "
         "400x240 320x240 240x160 160x120").split()
FRAMES, ZERO = 4, bytes(16)


def gaps(cam, fmt, size):
    """Return (frames seen, frames with gaps, worst number of empty blocks)."""
    w, h = size.split("x")
    p = Gst.parse_launch(
        f"pipewiresrc target-object=libcamera_input._base_i2c_ff160000_camera_{cam} num-buffers={FRAMES} ! "
        f"video/x-raw,format={fmt},width={w},height={h} ! appsink name=a sync=false")
    p.set_state(Gst.State.PLAYING)
    sink, seen, bad, worst = p.get_by_name("a"), 0, 0, 0
    while seen < FRAMES:
        sample = sink.emit("try-pull-sample", 4 * Gst.SECOND)
        if not sample:
            break
        buf = sample.get_buffer()
        ok, info = buf.map(Gst.MapFlags.READ)
        d = bytes(info.data)
        buf.unmap(info)
        n = sum(1 for o in range(0, len(d) - 15, 16) if d[o] == 0 and d[o:o + 16] == ZERO)
        seen, bad, worst = seen + 1, bad + (n > 0), max(worst, n)
    p.set_state(Gst.State.NULL)
    p.get_state(2 * Gst.SECOND)
    return seen, bad, worst


if len(sys.argv) < 2 or sys.argv[1] not in ("front", "rear"):
    sys.exit(__doc__)
Gst.init(None)
cam = {"front": "3c", "rear": "36"}[sys.argv[1]]
formats = sys.argv[2].split(",") if len(sys.argv) > 2 else ["I420", "NV12", "YUY2"]
clean = failed = 0
for fmt in formats:
    for size in sys.argv[3:] or SIZES:
        seen, bad, worst = gaps(cam, fmt, size)
        if seen == FRAMES and not bad:
            clean += 1
        else:
            failed += 1
            print(fmt, size, f"{bad} of {seen} frames have gaps, up to {worst} blocks" if seen else "no picture", flush=True)
print(f"{sys.argv[1]}: {clean} combinations clean, {failed} with gaps or no picture")
sys.exit(failed > 0)
