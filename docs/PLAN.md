# Findings, results and open points

User instructions are in the [README](../README.md). This file is for people working on the project.

Test tablets, both with Xfce on X11:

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
- After replacing libcamera, `pipewire` has to be restarted as well as `wireplumber`: every build signs its modules with
  a new key, and the running service still holds the old one.
- Firefox ESR and Chromium only look at V4L2 devices unless their PipeWire setting is on, and then report "no camera".
- PipeWire puts a rotation tag on every frame. Firefox, Chromium and `gtk4paintablesink` (Snapshot) follow it, but the
  libcamera plugin only ever sent a fixed value. The patched plugin reads the value from
  `$XDG_RUNTIME_DIR/camera-device-rotation`, which `scarlet-camera-rotation` writes from the orientation sensor.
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
- Only one tablet position can be tested at a time: stop `scarlet-camera-rotation` before simulating others, or it writes the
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

The table was made with desktop package 1.0 and 1.1. Package 1.2 has the same rotation code in a new form; for Debian 13 it is
built but was not installed on the ASUS yet.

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

## Not tested yet

- [ ] Acer: reboot, picture upright by eye, turning by hand, photo in Snapshot itself, Chromium
- [ ] ASUS: desktop package 1.2

- [ ] Recording videos in Snapshot
- [ ] A real video call
- [ ] Wayland desktops
- [ ] Modules on 6.18.66-stb-cbg+ (they build, and all symbols they need exist in that kernel)
- [ ] The device tree patch on a tablet (it compiles for dumo, inx and kd; the helper module covers it until then)
- [ ] The gain step 1/16 by measurement, and test patterns 2 to 4 of the rear sensor

## Next steps

- [ ] Offer `patches/velvetos` and `patches/linux` to hexdump0815's kernel repository
- [ ] Link the guide from imagebuilder's `systems/chromebook_gru/readme.md` and issue #391
- [ ] PipeWire: propose the rotation change, see [sending-to-pipewire.md](sending-to-pipewire.md)
- [ ] libcamera: rear camera support, see [sending-to-libcamera.md](sending-to-libcamera.md)
- [ ] Better colours: measure lens shading and colour profiles for both sensors with libcamera's tuning tool
- [ ] Publish the archives in `dist/` as a release

Say in every submission that AI was used. libcamera and Nura/postmarketOS do not accept such contributions. For the kernel,
a person has to review the patches and add their own Signed-off-by.

## Notes for the test tablets

- Work files are in `~/scarlet-camera` and `~/camera-work`. Temporary root access: `/etc/sudoers.d/camera-work`, remove when done.
- Do not suspend it (touchscreen can fail, imagebuilder issue #346).
- velvet-tools has `flash=auto`, so `vtbuild` flashes by itself. Set `flash=manual` before testing kernels.
