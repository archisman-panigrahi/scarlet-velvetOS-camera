# Cameras on Chromebook tablets with velvetOS (google-scarlet)

This makes the front and rear cameras work on the two RK3399 Chromebook tablets known as **scarlet**:

| Tablet | Code name | Status |
|---|---|---|
| ASUS Chromebook Tablet CT100 | dumo | Both cameras work. All testing was done here. |
| Acer Chromebook Tab 10 | dru | Not tested yet. It uses the same camera description, so it should work. Please report. |

You do **not** need a new kernel and nothing is flashed. You add five small driver files to the kernel you
already have, and install a patched `libcamera`.

Tested with velvetOS on Debian 13 (trixie), kernel `6.12.12-stb-cbg+`, Xfce on X11. Drivers also build for
`6.18.66-stb-cbg+`, but nobody has run those yet.

## Is this for my tablet?

Run this on the tablet:

```bash
grep -ao google,scarlet /proc/device-tree/compatible | head -1   # must print google,scarlet
uname -r                                                         # your kernel, needed below
```

Other Chromebooks have different camera hardware. For the Lenovo Duet (krane) see
[mt8183-isp50-port](https://github.com/Tinnci/mt8183-isp50-port).

## Install

You need two archives: `scarlet-camera-modules-<your kernel>.tar.gz` and `libcamera-debs-0.4.0-7+scarlet1.tar.gz`.
If this project's Releases page does not have them for your kernel, [build them](#build-the-files-yourself) first.

Copy both to the tablet, then run there:

**1. The drivers**

```bash
tar -xzf scarlet-camera-modules-*.tar.gz
cd scarlet-camera-modules-*/
sudo ./install.sh
sudo modprobe -a phy-rockchip-dphy-rx0 ov5695 ov2685 rockchip-isp1
cd ..
```

The script refuses to install if the files do not match your kernel. From the next boot on, the cameras should
load by themselves.

**2. libcamera and a camera app**

```bash
tar -xzf libcamera-debs-*.tar.gz
sudo apt update
sudo apt install ./libcamera-debs-*/*.deb libspa-0.2-libcamera gnome-snapshot
systemctl --user restart pipewire wireplumber
```

Restart both services, as shown. Otherwise PipeWire keeps using the old libcamera and apps find no camera.

**3. Try it**

```bash
cam -l
```

should end with

```
Available cameras:
1: Internal front camera (/base/i2c@ff160000/camera@3c)
2: Internal back camera (/base/i2c@ff160000/camera@36)
```

Now open **Snapshot** (called "Camera" in some menus). It can switch between the two cameras.

### Browsers

These settings exist in Debian's packages, but video calls have not been tested yet.

- **Firefox:** open `about:config` and set `media.webrtc.camera.allow-pipewire` to `true`, then restart Firefox.
- **Chromium:** open `chrome://flags/#enable-webrtc-pipewire-camera`, choose *Enabled*, then restart Chromium.

## After a kernel update

The driver files fit exactly one kernel version. After installing a new kernel, build and install the archive for
that version. The libcamera packages can stay.

## If something does not work

| Problem | What to do |
|---|---|
| `install.sh` says the modules are for another kernel | Build them for the version that `uname -r` prints. |
| `cam -l` shows no cameras | Run the `modprobe` line again, then `sudo dmesg \| grep -E 'ov5695\|ov2685\|rkisp1'`. You should see both sensors "Detected" and "registered rkisp1_mainpath". Your user must be in the `video` group (`groups`). |
| Only the front camera is listed | Debian's own libcamera is installed. `dpkg -l libcamera0.4` must show `+scarlet1`. |
| `cam -l` is fine, but apps see no camera | Check that `libspa-0.2-libcamera` is installed, then run `systemctl --user restart pipewire wireplumber`, or reboot. |
| The rear picture is upside down | `lsmod \| grep scarlet_camera_props` must print a line. If not, reinstall the drivers and reboot. |
| libcamera prints warnings such as "sensor kernel driver needs to be fixed" | Harmless. |

## Known limits

- Pictures are upright in **landscape**. In portrait they will be sideways.
- Pictures taken in dim light are dark and grainy. Colours have not been checked in good light.
- There is no autofocus control; the drivers do not offer one.
- The kernel may log "irq delay is too long, buffers might not be in sync" once. No bad pictures were seen from it.

## Uninstall

```bash
cd scarlet-camera-modules-*/ && sudo ./install.sh uninstall
sudo apt install --allow-downgrades libcamera0.4=0.4.0-7 libcamera-ipa=0.4.0-7 libcamera-tools=0.4.0-7 \
  libcamera-v4l2=0.4.0-7 gstreamer1.0-libcamera=0.4.0-7
```

## Build the files yourself

Use a normal PC with Linux and Docker; the tablet is too slow. The drivers take a few minutes including the
download, and need about 2 GB of disk space.

```bash
git clone <this repository> && cd <its folder>

# Copy the configuration of your kernel from the tablet. Replace the version with your "uname -r".
KVER=6.12.12-stb-cbg+
scp "linux@TABLET_ADDRESS:/boot/config-$KVER" .

scripts/build-modules.sh "$KVER" "config-$KVER"
scripts/build-libcamera-debs.sh
```

The results are in `dist/`. This works for velvetOS kernels because they are plain kernel.org releases with a few
unrelated patches, and do not enforce signed or versioned modules.

## Other operating systems

The same three things are needed everywhere:

1. **Kernel options**, as modules or built in: `CONFIG_VIDEO_ROCKCHIP_ISP1`, `CONFIG_PHY_ROCKCHIP_DPHY_RX0`,
   `CONFIG_VIDEO_OV5695`, `CONFIG_VIDEO_OV2685`. All four drivers are in mainline Linux, and the mainline device tree
   already describes both cameras.
2. **libcamera with the `rkisp1` pipeline**, plus
   [this patch](patches/libcamera-0.4.0-ov5695-sensor-helper.patch) for the rear camera. The front camera works
   without it. The patch is made for 0.4.0; newer versions may need it adjusted by hand.
3. **PipeWire's libcamera plugin**, so that apps can find the cameras.

The [kernel patches](patches/linux) are optional but recommended: they turn the rear picture the right way up, label
front and rear, and fix auto exposure at small sizes. They apply to Linux 6.12, 6.18 and 7.3.

On **postmarketOS / Nura** the kernel part already worked in
[this report](https://gitlab.postmarketos.org/postmarketOS/pmaports/-/issues/2214), so mainly the libcamera patch is
missing. That project does not accept contributions made with AI, and neither does libcamera. Do not send them the
patches from here.

## For velvetOS maintainers

[patches/velvetos](patches/velvetos) enables the four drivers in the `cbg` kernel. It applies to the `lts-v6.18` branch of
[linux-mainline-and-mali-generic-stable-kernel](https://github.com/hexdump0815/linux-mainline-and-mali-generic-stable-kernel).
With the [kernel patches](patches/linux) added as well, users would only need the libcamera packages.

## What is in this repository

| Folder | Content |
|---|---|
| `patches/` | Changes to Linux, libcamera and the velvetOS kernel configuration |
| `modules/` | A small helper that tells the drivers where each camera sits, for kernels without the device tree patch |
| `scripts/`, `docker/` | Build scripts for the PC |
| `tablet/` | Installer that goes into the driver archive |
| `tools/` | Test programs used during development |
| `docs/PLAN.md` | Findings, test results and open points |

## Credits and licence

The libcamera change builds on
[Kieran Bingham's patch from 2023](https://patchwork.libcamera.org/patch/18314/). The flip registers were taken from the
Linux `ov5675` driver and checked on this tablet.

Developed with the help of an AI assistant (Claude) and tested on real hardware. Treat it as experimental.
Patches are under the licence of the project they change; the helper module is GPL-2.0.
