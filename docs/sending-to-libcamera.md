# Sending OV5695 support to libcamera

What it would take to get the rear camera of the scarlet tablets into libcamera. Checked against libcamera's development version
on 29 December 2026.

**Short version:** the patch in this repository was made with AI, so **it must not be sent**, not even retyped. The way forward is
the [patch by Kieran Bingham from 2023](https://patchwork.libcamera.org/patch/18314/). Ask the project first, check the values
yourself, and write any change yourself.

## Their rules on AI

The full text is the [AI policy](https://gitlab.freedesktop.org/camera/libcamera/-/blob/master/Documentation/ai-policy.rst). Read it
yourself. In short:

- No code, documentation, commit messages, bug reports or messages to people made with AI, "in full or in part".
- No AI tools acting on their mailing list, chat or GitLab.
- They also ask contributors to avoid AI for debugging and for checking patches.
- They invite questions if something is unclear.

This file was written with AI too. **Do not copy text or code from it or from our patch.** The gain value was also found with AI.
Tell them that when you ask, and let them decide whether they want a patch from you.

## What is missing in libcamera

libcamera refuses the rear camera because it has no "sensor helper" for the OV5695. The front camera (OV2685) is already supported.
Kieran's patch adds the helper and the sensor's properties. Two people reviewed it, but it was never merged. It is still listed as
"new", and there is no later version.

## How our patch differs from Kieran's

| | Kieran, 2023 | Ours | How sure are we? |
|---|---|---|---|
| Gain divisor | 128 | 16 | Fairly sure, but **not measured** |
| Plain colour bars | pattern 2 | pattern 1 | Not sure. Kieran looked at the patterns; we only looked at number 1 |
| Bars fading to grey | pattern 4 | left out | Not sure, same reason |
| Comments, empty `sensorDelays` | none | added | Only form |

**Gain.** The Linux driver allows gain values from 16 (`0x10`) to 248 (`0xf8`). Divided by 16 that is 1x to 15.5x. Divided by 128
the lowest value would be 0.125x, and a sensor normally cannot go below 1x. The closely related OV5693 uses 16 in libcamera.
With 128 the camera still works, but libcamera's idea of the gain is wrong by a factor of 8.

**Test patterns.** Kieran wrote in the review that the numbers came from switching the patterns on and looking. That is better
evidence than ours. Look at all four before changing anything.

## Check it yourself

These checks need no AI. The commands were **not tried in this form yet**. Close all camera apps first and run them on the tablet,
with `tools/capture-raw.sh` from this repository copied there.

**Gain**

1. Fix the tablet in place, facing something evenly lit by steady light, not daylight.
2. Find the rear sensor and set a fixed exposure and gain:

   ```bash
   for m in /dev/media*; do media-ctl -d $m -e "ov5695 7-0036" 2>/dev/null; done    # prints e.g. /dev/v4l-subdev3
   v4l2-ctl -d /dev/v4l-subdev3 -c exposure=200,analogue_gain=16
   bash capture-raw.sh rear 0 gain16.raw
   ```

3. Repeat with gain 32, 64 and 128. Then cover the lens and take one dark picture for each gain.
4. Print the average brightness of each picture:

   ```bash
   python3 -c "import numpy,sys; a=numpy.fromfile(sys.argv[1],'>u2')>>6; print(a.mean(), a.max())" gain16.raw
   ```

5. Subtract the dark value from the bright one. If gain is proportional, each doubling of the gain doubles the result. The largest
   value must stay below about 1000; otherwise the picture is overexposed and you need a shorter exposure.

This shows that brightness is proportional to the gain value. That 16 means exactly 1x follows from the driver's lowest value; only
the sensor's datasheet could prove it.

**Test patterns**

```bash
for p in 1 2 3 4; do bash capture-raw.sh rear $p pattern$p.raw; done
```

Copy the files to a PC, turn them into pictures with `tools/raw2png.py pattern1.raw 2592 1944 pattern1.png`, and compare them.

## What changed in libcamera since 2023

Kieran's patch does not apply any more. Compare it with the neighbouring sensors in the current files:

- `src/ipa/libipa/camera_sensor_helper.cpp`: the gain is written differently, and `REGISTER_CAMERA_SENSOR_HELPER` takes the class first
  and the name second.
- The helpers there also set `exposureMargin_`: the smallest gap, in lines, between exposure time and frame length. The Linux driver for
  this sensor keeps a gap of 4 lines (`ov5695_set_ctrl` and the exposure limit in `ov5695.c`).
- Some also set `blackLevel_`. We have not measured it.
- The properties file moved to `src/libcamera/sensor/camera_sensor_properties.cpp` and has a new field, `sensorDelays`, which may be empty
  if nobody measured it.

## Steps

1. Read the AI policy and the [contribution guide](https://gitlab.freedesktop.org/camera/libcamera/-/blob/master/Documentation/contributing.rst).
2. Ask on the libcamera-devel mailing list or in the IRC channel `#libcamera` on OFTC. Mention the 2023 patch, that you have the
   tablet, and what AI was used for. Write it yourself.
3. If they agree, do the checks above.
4. Bring Kieran's patch up to date by hand. Keep Kieran as the author and keep the existing `Signed-off-by` line. Describe what you changed,
   and add your own `Signed-off-by`. Ask whether the old `Reviewed-by` lines still count after changes.
5. Build it and test it on the tablet.
6. Send it with `git send-email` to the mailing list. They do not use merge requests for this. [git-send-email.io](https://git-send-email.io)
   explains the setup.
7. Answer the reviewers yourself.

If they decline, offering to test on the tablet still helps: someone else could then finish the 2023 patch.

## Until then

velvetOS users can keep using the patched packages from this repository. The policy covers contributions to libcamera, not what others
ship.
