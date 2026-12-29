# Sending the rotation change to PipeWire

How the change in [patches/pipewire](../patches/pipewire) could become part of PipeWire. Checked against PipeWire's development version (1.7.0) on 29 December 2026.

**Short version:** do not send the patch as it is. Comment on
[issue #5130](https://gitlab.freedesktop.org/pipewire/pipewire/-/issues/5130) first, which asks for this feature, and agree on
a design. Then write a patch for that design.

## Their rules on AI

They are in [AGENTS.md](https://gitlab.freedesktop.org/pipewire/pipewire/-/blob/master/AGENTS.md). Read that file yourself before
you start; breaking the rules can lead to a permanent ban.

| | Allowed? |
|---|---|
| Code and commits written with AI | Yes, if you understand them, can explain them and take responsibility |
| Merge request opened by an AI tool | No, you open it yourself |
| Issue texts and comments written by AI | No |
| Replies to reviewers written by AI | No |
| "Co-authored-by" lines in commits | No |

This file was written with AI. **Do not copy sentences from it into an issue, comment or reply.** Use it to understand the
subject, then write in your own words.

## What the change does

PipeWire puts a rotation label (`SPA_META_VideoTransform`) on every camera frame. Firefox, Chromium and Snapshot read it and turn
the picture. The camera plugin sets the label once, when the buffers are created, so it never follows the tablet.

[device-rotation.hpp](../patches/pipewire/device-rotation.hpp) holds the new code. `apply.sh` adds one call to it for every finished
frame. It fits 1.4.2, 1.6.12 and the development version. For each frame it does this:

1. Read 0, 90, 180 or 270 from `$XDG_RUNTIME_DIR/camera-device-rotation`: how far the device is turned clockwise.
2. For a front camera use 360 minus that value, because it looks the other way.
3. Add it to the label the camera needs anyway, in steps of 90 degrees.

The program [scarlet-camera-rotation](../tablet/desktop/scarlet-camera-rotation) writes the file, using `iio-sensor-proxy`.

## Why it cannot go in as it is

- **The file is a private agreement** between two programs. PipeWire would have to support it forever.
- **It reads a file for every frame** in time-critical code. That is cheap here, but reviewers are right to object.
- **"0 degrees" means landscape here**, because these tablets have cameras mounted for landscape. Other devices differ.

## Questions to settle in the issue

1. **Who reads the sensor?** PipeWire, its session manager WirePlumber, the desktop, or a separate program?
2. **How does the value reach the camera plugin?** A setting on the camera node looks natural: the plugin already accepts
   brightness, exposure and others that way (`impl_node_set_param`, `SPA_PARAM_Props`).
3. **What is the reference position?** The way the screen is built in, or the way the camera is mounted?
4. **Follow the device or the screen?** They differ when the user has locked the screen rotation.
5. **How does a user switch it off?**

Facts worth mentioning, in your own words: you have a working version, on which tablet, with which PipeWire version, which three
apps already follow the label, and that AI helped to write it.

## Where the code is now

All in `spa/plugins/libcamera/`:

| Purpose | In 1.4.2 (`libcamera-utils.cpp`) | In 1.6.12 and 1.7.0 (`libcamera-source.cpp`) |
|---|---|---|
| Label set once (unchanged) | `mmap_init` | `spa_libcamera_alloc_buffers` |
| A frame is finished | `impl::requestComplete` | `handle_completed_request`, before the buffer is queued |
| Settings from outside | `impl_node_set_param` | `impl_node_set_param`, `SPA_PARAM_Props` |

In the newer versions `requestComplete` only passes the finished request on; `handle_completed_request` does the work.

**Direction of the label.** `spa/include/spa/buffer/meta.h` says the values are counter-clockwise, and that the label describes
the rotation that *was applied* to the picture. An app therefore turns the picture clockwise by the same amount. That is what
Firefox, Chromium and PipeWire's GStreamer source do, and what the patch relies on.
[Issue #5594](https://gitlab.freedesktop.org/pipewire/pipewire/-/issues/5594) reported this as a bug; it is closed and the
mapping is unchanged.

## Check that you can explain it

- Why does the front camera turn the opposite way?
- What happens with the label if the sensor picture is already flipped by libcamera?
- Why is the label set for every frame and not only when the tablet turns?
- What does the picture look like if nothing supplies a rotation?

## Steps

1. Read AGENTS.md and issue #5130.
2. Write your comment in the issue and wait for an answer on the design.
3. Create an account on gitlab.freedesktop.org and fork the project. New accounts may need approval before they can fork.
4. Write the change on top of the current `master`. AI may help with the code.
5. Build and test it, on the tablet if possible. Say in the merge request what you tested and on which version.
6. Keep the commit message to what changes and why. No "Co-authored-by" line.
7. Open the merge request yourself and answer the reviewers yourself.

Tests done so far. With 1.4.2 on an ASUS CT100: all four positions with both cameras in Firefox 153, Chromium 156 and
Snapshot's video chain, turning the tablet by hand, and switching rotation off while a camera was running.
With 1.6.12 on an Acer Tab 10: all four simulated
positions with both cameras in Firefox 153 and Snapshot's video chain. Not tested: the development version, Wayland.

## Not part of this

The crash when a photo is saved (`v4l2jpegenc ! jpegparse ! jifmux`) belongs to **GStreamer**, not PipeWire. It happens
with 1.26.2 but no longer with 1.28.9, so there may be nothing left to report.
