# Findings, results and open points

User instructions are in the [README](../README.md). This file is for people working on the project.

Test tablets, both with Xfce on X11 (the Acer later also with GNOME on Wayland):

| | ASUS Chromebook Tablet CT100 | Acer Chromebook Tab 10 |
|---|---|---|
| Hardware | `dumo`, scarlet sku0 | `scarlet` sku7 |
| Kernel | 6.12.12-stb-cbg+ | 6.18.26-stb-cbg+ |
| System | Debian 13, libcamera 0.4.0, PipeWire 1.4.2 | Debian 14 (forky), libcamera 0.8.0, PipeWire 1.6.12 |

## Findings

- Scarlet is a Rockchip RK3399 with the mainline `rkisp1` image processor. MediaTek ports such as mt8183-isp50 do not apply.
- Rear camera: `ov5695` at i2c 7-0036, 2 lanes. Front camera: `ov2685` at 7-003c, 1 lane. Both feed `isp0`.
- The mainline device tree already describes and enables all of it. velvetOS kernels only leave four drivers off:
  `VIDEO_ROCKCHIP_ISP1`, `PHY_ROCKCHIP_DPHY_RX0`, `VIDEO_OV5695`, `VIDEO_OV2685`.
- These kernels have neither MODVERSIONS nor module signing, so matching add-on modules load without a new kernel.
- `rockchip-isp1` needs `phy-rockchip-dphy-rx0`, but modprobe does not know that. udev loads both at boot; by hand, name both.
- libcamera refuses the rear camera without a sensor helper. The gain step is 1/16: the driver's range starts at 0x10,
  and a sensor cannot amplify less than 1x. The 2023 patch used 1/128.
- The rear sensor is mounted upside down. Registers 0x3820 and 0x373d flip it like on the ov5675, keeping the Bayer order.
- The ov5695 driver kept the exposure limit of the previous mode, so libcamera asked for 33 ms in 17 ms frames. Fixed.
- The RK3399 image processor skips blocks of the colour planes at the start of some memory pages when it writes them in bursts
  of 64 and the planes are not aligned. Browsers showed it as short green lines at 1600x900 (I420). Same places in every
  frame, both cameras, also without PipeWire. The sensors' raw pictures are clean. Kernel patch 0005 sets the burst length to 16.
  With 32 some sizes still fail. With 16 only 1400x1050 and 854x480 keep a few gaps of 16 to 24 bytes, because their colour
  lines are not a multiple of 16 bytes long. `tools/check-picture-gaps.py` finds such gaps.
- Two login sessions of the same user run two copies of `vt-camera-rotation` (called `scarlet-camera-rotation` until version 1.3). Until desktop package 1.3 they shared one
  temporary file, which gave errors in the log, and the copy that ended first removed the rotation value of the other.
- After replacing libcamera, `pipewire` has to be restarted as well as `wireplumber`: every build signs its modules with
  a new key, and the running service still holds the old one.
- The kernel log sometimes shows "irq delay is too long, buffers might not be in sync" with a trace from `rkisp1_isp_isr`. It is
  a check in the mainline driver for a camera interrupt that was answered late. Seen 7 times in five boots of the Acer and
  once on the ASUS; the cameras kept running at 30 fps.
- The touchscreen of the Acer used for testing is probably broken: `elants_i2c 3-0010: nothing at this address` at every boot checked
  since 2026-12-13, before any camera work. The pen digitizer is found.
- Firefox ESR and Chromium only look at V4L2 devices unless their PipeWire setting is on, and then report "no camera".
- PipeWire puts a rotation tag on every frame. Firefox, Chromium and `gtk4paintablesink` (Snapshot) follow it, but the
  libcamera plugin only ever sent a fixed value. The patched plugin reads the value from
  `$XDG_RUNTIME_DIR/camera-device-rotation`, which `vt-camera-rotation` writes from the orientation sensor.
- The sensor calls landscape `left-up`, the same position as `xrandr --rotate left`. The front camera turns the other way.
- `v4l2jpegenc ! jpegparse ! jifmux` crashes GStreamer 1.26.2 (Debian 13) even with a test picture, so it is not a camera
  problem. GStreamer 1.28.9 (Debian 14) does not crash.
  Camera apps save photos that way. The desktop package makes GStreamer use the software encoder.
- Only the scarlet device trees describe `ov5695`, `ov2685` and `isp0`. The other gru machines, kevin and bob, are laptops
  without such entries. The Nura wiki lists kevin's camera as working and bob's as untested.
- One set of patches serves Debian 13 and 14. The kernel patches and the libcamera patch fit both. PipeWire moved the code to
  another file, so `patches/pipewire/apply.sh` finds the right one and adds the call to the shared `device-rotation.hpp`.
- libcamera 0.8 renamed `CameraLocationFront` to `LocationFront`; `device-rotation.hpp` handles both.
- Debian 14 changes often. A newer libcamera or PipeWire there replaces the patched packages, which then have to be rebuilt.
- Only one tablet position can be tested at a time: stop `vt-camera-rotation` before simulating others, or it writes the
  real position in between.
- `vtinstall` copies the whole system to another disk and wipes that disk. It is not for installing kernels; those use
  `vtbuild`, `vttest` (one trial boot) and `vtflash`.

## Tested on the ASUS (dumo)

| Test | Result |
|---|---|
| Colour bars, raw, both cameras, full size | Correct, 30 fps |
| Real photos, both cameras, full size | Sharp; dark and grainy in a dim room |
| Rear picture rotated by libcamera (sensor registers read while streaming) | Yes, at 1280x960 and 2592x1944 |
| Rear exposure limit at 1296x972 | 16.6 ms, 60 fps |
| 600 frames per camera at 1280x720 | 30 fps, none dropped, `irq_delay` counter unchanged |
| PipeWire and camera portal | Both cameras listed as front and back, 30 fps at 1280x720 |
| Drivers unloaded, then loaded by udev as at boot | Works |
| Reboot | Both cameras come up by themselves |
| Rear picture in Snapshot, judged by eye | Upright, colours look right but could be better |
| Firefox ESR 153 and Chromium 156, fresh profile, no manual setting | Both cameras, 1280x720, about 30 fps |
| Firefox and Chromium, tried by the tablet's owner | Both cameras work |
| Turning the tablet by hand | Picture stays upright |
| Taking a photo in Snapshot | Works |
| Rotation value 0, 90, 180, 270 while streaming, both browsers, both cameras | Picture turns the right way each time |
| Same with Snapshot's video sink and camerabin | Live view turns; photos get the matching EXIF orientation |
| Orientation sensor program | Reports landscape correctly, survives a restart of iio-sensor-proxy |
| `scarlet-camera-rotation on`, `off`, `status` | Work while a camera runs; the setting survives restarts |
| README install steps | Work |
| Picture gaps before kernel patch 0005, 10 sizes in I420 and NV12 | The same ones as on the Acer |
| Picture gaps with it, both cameras | Clean except 1400x1050 and 854x480, as on the Acer |
| Speed with it: 2592x1944 rear, 1600x1200 front, three formats, 150 frames each | 30 fps. Rear YUYV loses 2 or 3 frames in some runs; it also did with the previous driver |
| Desktop package 1.3 | Installs over 1.1; both cameras listed; `on` and `off` work |

The table was made with desktop package 1.0 and 1.1. Later packages have the same rotation code in a new form; the four
positions were not simulated again on the ASUS with it.

## Tested on the Acer (scarlet)

| Test | Result |
|---|---|
| Sensors | Both detected, no driver errors |
| Colour bars, raw, both cameras, full size | Correct, 30 fps |
| Debian's own libcamera 0.8.0 | Front camera only, so the patch is still needed |
| Patched libcamera, both cameras, 1280x720 and full size | 30 fps |
| Firefox ESR 153, fresh profile, no manual setting | Both cameras; picture turns the right way in all four simulated positions |
| Snapshot's video sink and camerabin | Live view turns; photos get the matching EXIF orientation |
| Orientation sensor | Agrees with the screen in landscape (`left-up`) |
| Drivers unloaded, then loaded by udev as at boot | Works |
| Reboot, after an `apt` upgrade | Both cameras come up by themselves, patched packages still in place |
| Picture gaps before kernel patch 0005 | 1600x900, 1440x900, 960x540, 800x600, 400x240 (I420), 1400x1050 and 854x480 (all but YUY2) |
| Picture gaps with it: 29 sizes front, 14 rear, in I420, NV12 and YUY2 | Clean except 1400x1050 and 854x480, which keep 3 to 6 tiny ones |
| Speed with it: 2592x1944 rear, 1600x1200 front, three formats, 150 frames each | 30 fps, none dropped |
| Firefox ESR in GNOME on Wayland | Both cameras, 30 fps; picture turns the right way in all four simulated positions |

## Tested with kernel 6.18.71-stb-cbg on both tablets

Built on 2026-12-29 with the lines of velvetOS's `readme.cbg` plus the four options and kernel patches 0001 to 0005, without any
add-on modules. It is now the permanent kernel of both test tablets.

| Test | Result |
|---|---|
| Start, Wi-Fi, sound and graphics devices compared with the old kernel | As before, no new errors caused by the kernel |
| Drivers | All four come from the kernel; the helper module is not loaded |
| Device tree patch | Works: location and rotation of both cameras are there without the helper module |
| Both cameras, 1280x720 and full size | 30 fps |
| Picture gaps, 10 sizes in I420 and NV12, both cameras | Clean |
| Snapshot, tried by the tablets' owner | Both cameras work; judged upright on the Acer |
| ASUS: libcamera 0.4.0-7+scarlet2, PipeWire plugin 1.4.2-1+scarlet3, `vt-camera-desktop` 1.4 | 30 fps, 6 combinations per camera clean, picture turns the right way in Firefox in all four simulated positions |
| The same packages in a simulated velvetOS repository | Debian 13 installs them, Debian 14 refuses them and keeps its own |

## Front camera dark in every session (found 2026-12-29)

The `ov2685` driver offers gain codes from 0, but 0x80 is a gain of 1x. libcamera starts every stream at the lowest gain. If the
stream is closed within the first frames, the sensor keeps gain 0, and auto exposure never leaves it, because exposure times
zero is zero. Reproduced on the ASUS by setting `analogue_gain` to 0. Setting it to any normal value frees it. The driver is the
same in 6.12.12, so it is not new. Kernel patch 0006 starts the range at 0x80. Tested on the ASUS as a module: the camera recovers
after the lowest values were set by hand, and after six streams that were stopped within 1 to 6 frames.

## Not tested yet

- [ ] Acer: turning by hand, photo in Snapshot itself, Chromium
- [ ] Recording videos in Snapshot
- [ ] A real video call
- [ ] Wayland desktops other than GNOME, and camera apps on Wayland
- [ ] Modules on 6.12.42, 6.18.34, 6.18.66 and 7.3.7-stb-cbg+, and the separate ones for 6.18.71 (they build; checked against the released
  kernels: all symbols they need exist, and version text and module structure size match)
- [ ] The add-on `ov2685` drivers with patch 0006 for 6.12.12 and 6.18.26 on a tablet (tested with 6.18.71 only; the other
  four drivers in these archives are the same files as in the first release)
- [ ] `install.sh` on a tablet that needs the add-on drivers (tested on the ASUS with drivers in the kernel, the rest in containers)
- [ ] The device tree patch on a scarlet with the `inx` panel, sku 2, 4 or 6 (it compiles; `dumo` and `kd` are tested)
- [ ] The gain step 1/16 by measurement, and test patterns 2 to 4 of the rear sensor

## Shipping libcamera and PipeWire changes with velvetOS

- velvetOS has its own package repository, `repo.velvet-os.org`, built from https://gitlab.com/velvet-os/velvet-repo. Ready `.deb`
  files go into `source/packages/other/prebuilt/` by merge request. It has one area for all Debian versions and all devices, and
  the pin in imagebuilder does not match it, so apt gives it the normal priority 500 instead of 100. In September 2026
  hexdump0815 was thinking about dropping it (velvet-os.github.io issue 37).
- So packages with Debian's names must not go there: a Debian 14 `libcamera-ipa` would be offered to Debian 13 users of every device.
- Decided on 2026-12-29: patched packages with Debian's names, for Debian 13 only. They depend on libc 2.41, so no other release
  can install them. Debian 14 would need the add-on package described next.
- An add-on package that replaces nothing is possible. Tested on the ASUS (Debian 13) with temporary settings: our libcamera 0.4.0,
  its rkisp1 module and our PipeWire plugin in a private folder, found through `SPA_PLUGIN_DIR` and `LIBCAMERA_IPA_MODULE_PATH`
  in the PipeWire and WirePlumber services. Both cameras stream, no gaps, rotation works in Firefox. This build must not
  be used on Debian 14: on the Acer (PipeWire 1.6.12, kernel 6.18.71) the whole tablet froze within seconds, twice out of two
  tries, without any message in the kernel log. Eight restarts of PipeWire with the installed 0.8.0 packages just before were
  fine. Debian 14 needs its own build. Why the kernel lets this freeze the machine, and whether 6.18.26 does too, is not known.
- Adding only our module to Debian's own libcamera works on Debian 14, also with rotation. On Debian 13 it does not: libcamera 0.4.0
  runs a module it did not sign in a separate process, PipeWire's service forbids that, and without that rule only the front camera
  streamed.
- imagebuilder can install extra packages for one system in `systems/<system>/postinstall-chroot.sh`; gru has no such file yet.

## Making a release

Build all archives with the scripts in `scripts/`, set `version` and the file names in `install.sh`, then upload the archives, `install.sh` and a
`SHA256SUMS` of the archives under that version as tag. `SCARLET_CAMERA_FILES=file:///folder` makes `install.sh` use local files for tests.

## Next steps

Sent to velvetOS on 2026-12-29, waiting for review:

- Kernel: [linux-mainline-and-mali-generic-stable-kernel #23](https://github.com/hexdump0815/linux-mainline-and-mali-generic-stable-kernel/pull/23)
- Packages for Debian 13: [velvet-repo !5](https://gitlab.com/velvet-os/velvet-repo/-/merge_requests/5)
- Installing them in new gru images: [imagebuilder #472](https://github.com/velvet-os/imagebuilder/pull/472). Needs the other two first.

Open:

- [ ] Debian 14 package for the velvetOS repository, which needs the add-on design described above
- [ ] PipeWire: propose the rotation change, see [sending-to-pipewire.md](sending-to-pipewire.md)
- [ ] libcamera: rear camera support, see [sending-to-libcamera.md](sending-to-libcamera.md)
- [ ] Better colours: measure lens shading and colour profiles for both sensors with libcamera's tuning tool

Say in every submission that AI was used. libcamera and Nura/postmarketOS do not accept such contributions. For the kernel,
a person has to review the patches and add their own Signed-off-by.

## Notes for the test tablets

- Work files are in `~/scarlet-camera` and `~/camera-work`. Temporary root access: `/etc/sudoers.d/camera-work`, remove when done.
- Do not suspend it (touchscreen can fail, imagebuilder issue #346).
- velvet-tools has `flash=auto`, so `vtbuild` flashes by itself. Set `flash=manual` before testing kernels.
