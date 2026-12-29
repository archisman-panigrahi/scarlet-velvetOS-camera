#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Check that Snapshot's kind of pipeline follows the rotation tag: live view and saved photo.
Uses camerabin and gtk4paintablesink as Snapshot does, without a window. Photos are deleted."""
import gi, os, struct, sys, tempfile
for n, v in (("Gst", "1.0"), ("Gtk", "4.0")): gi.require_version(n, v)
from gi.repository import Gst, Gtk, GLib
Gst.init(None); print("gtk", Gtk.init_check())
target = os.environ["XDG_RUNTIME_DIR"] + "/camera-device-rotation"
before = open(target).read() if os.path.exists(target) else None
tmp = tempfile.mkdtemp(prefix="camtest-"); loop = GLib.MainLoop()
def wait(ms): GLib.timeout_add(ms, loop.quit); loop.run()

def jpeg(path):
    d = open(path, "rb").read(); i = 2; size = exif = None
    while i < len(d) - 4 and d[i] == 0xFF:
        m, n = d[i + 1], struct.unpack(">H", d[i + 2:i + 4])[0]; seg = d[i + 4:i + 2 + n]
        if 0xC0 <= m <= 0xC2: size = struct.unpack(">HH", seg[1:5])[::-1]
        if m == 0xE1 and seg[:4] == b"Exif":
            t = seg[6:]; e = "<" if t[:2] == b"II" else ">"; o = struct.unpack(e + "I", t[4:8])[0]
            for k in range(struct.unpack(e + "H", t[o:o + 2])[0]):
                q = t[o + 2 + 12 * k:o + 14 + 12 * k]
                if struct.unpack(e + "H", q[:2])[0] == 0x112: exif = struct.unpack(e + "H", q[8:10])[0]
        if m == 0xDA: break
        i += 2 + n
    return size, exif

try:
    for node in sys.argv[1:]:
        cb = Gst.ElementFactory.make("camerabin"); w = Gst.ElementFactory.make("wrappercamerabinsrc"); s = Gst.ElementFactory.make("pipewiresrc")
        s.set_property("target-object", node); w.set_property("video-source", s); cb.set_property("camera-source", w)
        sink = Gst.ElementFactory.make("gtk4paintablesink"); p = sink.get_property("paintable")
        b = Gst.Bin.new(); c = Gst.ElementFactory.make("videoconvert"); b.add(c); b.add(sink); c.link(sink)
        b.add_pad(Gst.GhostPad.new("sink", c.get_static_pad("sink"))); cb.set_property("viewfinder-sink", b)
        cb.set_property("viewfinder-caps", Gst.Caps.from_string("video/x-raw,width=1280,height=720")); cb.set_property("image-capture-caps", Gst.Caps.from_string("video/x-raw,width=1280,height=720"))
        cb.set_property("mode", 1); cb.set_state(Gst.State.PLAYING); wait(3000)
        for turn in (0, 90, 180, 270):
            open(target, "w").write(str(turn)); wait(1200)
            view = p.get_intrinsic_width(), p.get_intrinsic_height()
            f = f"{tmp}/{turn}.jpg"; cb.set_property("location", f); cb.emit("start-capture"); wait(2500)
            print(node[-2:], "turned", turn, "live view", view, "photo size, EXIF orientation", jpeg(f) if os.path.exists(f) else "no photo", flush=True)
            m = cb.get_bus().pop_filtered(Gst.MessageType.ERROR)
            if m: print("error", m.parse_error()[0].message)
        cb.set_state(Gst.State.NULL)
finally:
    if before is None: os.path.exists(target) and os.remove(target)
    else: open(target, "w").write(before)
    for f in os.listdir(tmp): os.remove(tmp + "/" + f)
    os.rmdir(tmp)
