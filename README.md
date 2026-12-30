# Cameras on Chromebook tablets with velvetOS (google-scarlet)

This makes the front and rear cameras work on the two RK3399 Chromebook tablets known as **scarlet**:

| Tablet | Code name | Status |
|---|---|---|
| ASUS Chromebook Tablet CT100 | dumo | Both cameras work, confirmed in daily use: Snapshot, photos, Firefox, Chromium, turning the tablet, reboot. |
| Acer Chromebook Tab 10 | dru, scarlet | Both cameras work, also after a reboot: upright in Snapshot, Firefox, photos, all four positions (simulated). Turning by hand is still to be tried. |

**[How to install](#how-to-install)**: one command and a restart. You do not need a new kernel and nothing is flashed.

The same set of patches works for Debian 13 and 14. The finished packages are different for each, because every Debian version
has its own libcamera and PipeWire.

| | Debian 13 (trixie) | Debian 14 (forky, not released yet) |
|---|---|---|
| libcamera | 0.4.0-7 | 0.8.0-4 |
| PipeWire | 1.4.2-1 | 1.6.12-1+b2 |
| Tested on | ASUS, kernels 6.12.12-stb-cbg+ and 6.18.71-stb-cbg | Acer, kernels 6.18.26-stb-cbg+ and 6.18.71-stb-cbg |

Both tests used Xfce on X11. Firefox was also tested in GNOME on Wayland on the Acer.

## How to install

You need velvetOS with **Debian 13 or 14** on one of the two tablets above.

**1.** Run this in a terminal **on the tablet**:

```bash
curl -fsSL https://github.com/archisman-panigrahi/scarlet-velvetOS-camera/releases/latest/download/install.sh | sudo bash
```

**2.** Restart the tablet.

**3.** Open **Snapshot** (called "Camera" in some menus). It can switch between the front and rear camera.

After a **kernel update**, run the same command again.

### What the command installs

| Part | Why |
|---|---|
| Camera drivers | velvetOS kernels leave them out. They are added to the kernel you have; the kernel is not replaced. Skipped if your kernel already has them. |
| Patched libcamera | Without the patch, the rear camera is not found. |
| Patched camera plugin for PipeWire, and `vt-camera-desktop` | Keeps the picture upright when you turn the tablet, and lets Firefox and Chromium use the cameras. The rest of PipeWire stays as it is. |
| Snapshot | A camera app. |

There are ready-made drivers for these kernels (`uname -r` shows yours):

| Kernel | Drivers tested on a tablet |
|---|---|
| 6.12.12-stb-cbg+ | Yes, on the ASUS (front camera driver changed since) |
| 6.12.42-stb-cbg+ | No |
| 6.18.26-stb-cbg+ | Yes, on the Acer (front camera driver changed since) |
| 6.18.34-stb-cbg+ | No |
| 6.18.66-stb-cbg+ | No |
| 6.18.71-stb-cbg and 6.18.71-stb-cbg+, for a kernel you compiled with velvetOS's settings | Yes, on both, but built into the kernel's own files |
| 7.3.7-stb-cbg+ | No |

"No" means that they were only checked against the released kernel on a PC. If you try one, please report how it went. For any
other kernel the script stops without changing anything; then [build the drivers yourself](#build-the-files-yourself).

On Debian 13 the script also [holds](#after-an-update) the patched packages, so that `apt upgrade` does not replace them.

To read the [script](install.sh) before you run it, download it with
`curl -fsSLO https://github.com/archisman-panigrahi/scarlet-velvetOS-camera/releases/latest/download/install.sh`, then start it with `sudo bash install.sh`.

### Install by hand

Use this for files you built yourself. Otherwise the command above does the same. Copy the three archives for your
kernel and Debian version to the tablet, from the [Releases page](https://github.com/archisman-panigrahi/scarlet-velvetOS-camera/releases/latest) or from `dist/`:

```bash
# Drivers. Skip this if "/usr/sbin/modinfo -n ov5695" prints a path with /kernel/ in it.
tar -xzf scarlet-camera-modules-*.tar.gz
sudo ./scarlet-camera-modules-*/install.sh

# libcamera, PipeWire plugin, desktop settings and a camera app
tar -xzf libcamera-debs-*.tar.gz
tar -xzf vt-camera-desktop-*.tar.gz
sudo apt update
sudo apt install ./libcamera-debs-*/*.deb ./vt-camera-desktop-*/*.deb gnome-snapshot
```

Then restart the tablet. `cam -l` should list a front and a back camera.

### Browsers

Firefox ESR and Chromium from Debian can use both cameras. Close the browser completely and start it again after the
installation. Pick the front or back camera in the website's own settings; browsers start with the back camera.

The `vt-camera-desktop` package switches on the setting that both browsers need. For other browsers, do it by hand:

- **Firefox** from another source: set `media.webrtc.camera.allow-pipewire` to `true` in `about:config`.
- **Chrome-like browsers:** enable `chrome://flags/#enable-webrtc-pipewire-camera`.

### Turning the tablet

Pictures stay upright however you hold the tablet. A small program, `vt-camera-rotation`, reads the orientation
sensor. It starts with the desktop, works on X11 and Wayland, and does not care how or whether you rotate the screen.

You can switch it off, for example when the tablet lies on a table and the picture turns at the wrong moment:

```bash
vt-camera-rotation off      # pictures stay as they are in landscape
vt-camera-rotation on       # the default
vt-camera-rotation status
```

This takes effect immediately, also during a video call, and is remembered. Every user of the tablet has their own setting.

The program is not limited to the scarlet tablets. On other devices it guesses from the shape of the screen how the cameras are
mounted. If pictures are turned the wrong way there, switch it off and report the device.

## After an update

- **New kernel:** the drivers fit exactly one kernel version. Run the [install command](#how-to-install) again.
- **Debian 13:** the install command holds the patched packages (`apt-mark hold`), because `apt upgrade` would otherwise replace them
  with a newer libcamera from `trixie-backports`, which velvetOS images have enabled. If you installed by hand, do it yourself:
  `sudo apt-mark hold libcamera0.4 libcamera-ipa libcamera-tools libcamera-v4l2 gstreamer1.0-libcamera libspa-0.2-libcamera`
- **Debian 14** still changes almost daily, so nothing is held there. When Debian publishes a newer libcamera or PipeWire, `apt upgrade`
  replaces the patched packages, and the rear camera or the rotation stops working until this project has new ones.

## Is this for my device?

Run this on the tablet:

```bash
grep -ao google,scarlet /proc/device-tree/compatible | head -1   # must print google,scarlet
uname -r                                                         # your kernel, needed below
cat /etc/debian_version                                          # 13.x, or forky/sid for Debian 14
```

### Other Chromebooks

- **Laptops of the same RK3399 family (google-gru)** do not need this project. Linux describes these camera chips only
  for the scarlet tablets; the laptops have no such entry.
  - *Samsung Chromebook Plus (kevin):* the camera is
    [listed as working](https://wiki.nura.eco/wiki/Samsung_Chromebook_Plus_(google-kevin)) with mainline Linux.
  - *ASUS Chromebook Flip C101PA (bob):* most likely an ordinary USB camera too, which velvetOS kernels already support,
    but we found no test report. If you own one, please run `lsusb` and `cam -l` or open a camera app, and report.
- **Lenovo Duet (krane)** has a different chip: see [mt8183-isp50-port](https://github.com/Tinnci/mt8183-isp50-port).

## If something does not work

| Problem | What to do |
|---|---|
| The script finds no drivers for your kernel | [Build them](#build-the-files-yourself) for the version that `uname -r` prints. |
| The script says the packages do not fit | On Debian 14, first run `sudo apt update && sudo apt upgrade`. If it still happens, Debian has newer versions than the [table above](#cameras-on-chromebook-tablets-with-velvetos-google-scarlet). |
| `cam -l` shows no cameras | Run `sudo modprobe -a phy-rockchip-dphy-rx0 ov5695 ov2685 rockchip-isp1`, then `sudo dmesg \| grep -E 'ov5695\|ov2685\|rkisp1'`. You should see both sensors "Detected" and "registered rkisp1_mainpath". Your user must be in the `video` group (`groups`). |
| Only the front camera is listed | Debian's own libcamera is installed. `dpkg -l libcamera0.4` must show `+scarlet`. |
| `cam -l` is fine, but apps see no camera | Check that `libspa-0.2-libcamera` is installed, then run `systemctl --user restart pipewire wireplumber`, or reboot. |
| A browser finds no camera | Close all its windows and start it again. `dpkg -l vt-camera-desktop` must show the package as installed (`ii`). |
| The camera app closes when you take a photo | Log out and back in. `echo $GST_PLUGIN_FEATURE_RANK` must contain `v4l2jpegenc:NONE`. |
| The picture does not turn with the tablet | `vt-camera-rotation status` must say that it is on, and `pgrep -f vt-camera-rotation` must print a number. If not, log out and back in. |
| The rear picture is upside down | `lsmod \| grep scarlet_camera_props` must print a line. If not, reinstall the drivers and reboot. |
| The front picture stays very dark, also in good light | Restart the tablet. If it keeps happening, run the install command again: drivers from before release v1.4 have this problem. |
| Short green lines in the picture | The drivers are from before 29 December 2026. Install the current ones and reboot. |
| libcamera prints warnings such as "sensor kernel driver needs to be fixed" | Harmless. |

## Known limits

- In portrait, Firefox may crop the picture to a square when a website asks for a wide one. Chromium does not.
- Photos taken in portrait are saved with an orientation mark, which nearly all viewers follow.
- Colours are usable but not tuned: nobody has measured a colour profile for these two sensors in libcamera yet.
- Pictures taken in dim light are dark and grainy.
- There is no autofocus control; the drivers do not offer one.
- At 1400x1050 and 854x480 a few tiny green dots can remain. All other common sizes are clean.
- The kernel may log "irq delay is too long, buffers might not be in sync" once. No bad pictures were seen from it.

## Uninstall

```bash
curl -fsSL https://github.com/archisman-panigrahi/scarlet-velvetOS-camera/releases/latest/download/install.sh | sudo bash -s uninstall
```

This removes the drivers and settings and brings back Debian's own packages. Snapshot stays. Restart the tablet afterwards.

## Build the files yourself

Use a normal PC with Linux and Docker; the tablet is too slow. The drivers take a few minutes including the
download, and need about 2 GB of disk space.

```bash
git clone https://github.com/archisman-panigrahi/scarlet-velvetOS-camera && cd scarlet-velvetOS-camera

# Copy the configuration of your kernel from the tablet. Replace the version with your "uname -r".
KVER=6.12.12-stb-cbg+
scp "linux@TABLET_ADDRESS:/boot/config-$KVER" .

scripts/build-modules.sh "$KVER" "config-$KVER"
scripts/build-libcamera-debs.sh trixie    # Debian 13. For Debian 14, write "forky" in both lines
scripts/build-desktop-debs.sh trixie
```

The results are in `dist/`; see [Install by hand](#install-by-hand). This works for velvetOS kernels because they are plain kernel.org releases with a few
unrelated patches, and do not enforce signed or versioned modules.

## Other operating systems

The same three things are needed everywhere:

1. **Kernel options**, as modules or built in: `CONFIG_VIDEO_ROCKCHIP_ISP1`, `CONFIG_PHY_ROCKCHIP_DPHY_RX0`,
   `CONFIG_VIDEO_OV5695`, `CONFIG_VIDEO_OV2685`. All four drivers are in mainline Linux, and the mainline device tree
   already describes both cameras.
2. **libcamera with the `rkisp1` pipeline**, plus
   [this patch](patches/libcamera-ov5695-sensor-helper.patch) for the rear camera. The front camera works
   without it. The same patch fits 0.4.0 and 0.8.0; later versions may need it adjusted by hand.
3. **PipeWire's libcamera plugin**, so that apps can find the cameras.

Browsers need the settings described under [Browsers](#browsers). To keep pictures upright when the tablet is turned, add
the [PipeWire change](patches/pipewire) with `patches/pipewire/apply.sh <source folder>` (PipeWire 1.4 to 1.6) and start
[vt-camera-rotation](tablet/desktop/vt-camera-rotation) (argument `run`) together with the desktop; it needs `iio-sensor-proxy` and
Python's GObject bindings.

If the camera app closes when you take a photo, set `GST_PLUGIN_FEATURE_RANK=v4l2jpegenc:NONE`: on Debian 13 the
hardware JPEG encoder crashes GStreamer when it saves a photo. Debian 14 does not have this problem.

The [kernel patches](patches/linux) are optional but recommended: they turn the rear picture the right way up, label
front and rear, fix auto exposure at small sizes, remove short green lines that some picture sizes have, and keep the front picture from getting
stuck dark. They apply to Linux 6.12, 6.18 and 7.3.

On **postmarketOS / Nura** the kernel part already worked in
[this report](https://gitlab.postmarketos.org/postmarketOS/pmaports/-/issues/2214), so mainly the libcamera patch is
missing. That project does not accept contributions made with AI, and neither does libcamera. Do not send them the
patches from here.

## For velvetOS maintainers

[patches/velvetos](patches/velvetos) enables the four drivers in the `cbg` kernel. It applies to the `lts-v6.18` branch of
[linux-mainline-and-mali-generic-stable-kernel](https://github.com/hexdump0815/linux-mainline-and-mali-generic-stable-kernel).
The kernel patches apply to 6.18.71 together with the patches in `readme.cbg`, and to 7.3.7. Only the scarlet tablets use these
drivers; kevin and bob do not.
With the [kernel patches](patches/linux) added as well, users only need the libcamera and desktop packages. This was tested on
both tablets with 6.18.71-stb-cbg, built with the steps in `readme.cbg`.

## What is in this repository

| Folder | Content |
|---|---|
| `patches/` | Changes to Linux, libcamera, PipeWire and the velvetOS kernel configuration |
| `modules/` | A small helper that tells the drivers where each camera sits, for kernels without the device tree patch |
| `install.sh` | The installer for the tablet |
| `scripts/`, `docker/` | Build scripts for the PC |
| `tablet/` | Files for the tablet: driver installer, browser and photo settings, rotation program |
| `tools/` | Test programs used during development |
| `LICENSE`, `LICENSES/` | Licence texts, see below |
| `docs/PLAN.md` | Findings, test results and open points |
| `docs/sending-to-pipewire.md`, `docs/sending-to-libcamera.md` | How the changes could be offered to those projects, and their rules on AI |

## Credits and licence

The libcamera change builds on
[Kieran Bingham's patch from 2023](https://patchwork.libcamera.org/patch/18314/). The flip registers were taken from the
Linux `ov5675` driver and checked on this tablet.

Developed with the help of an AI assistant (Claude) and tested on real hardware. Treat it as experimental.

| Part | Licence |
|---|---|
| Scripts, tools, tablet files and documentation | [GPL-2.0-or-later](LICENSE): version 2 or, if you prefer, version 3 |
| `patches/linux`, `patches/velvetos`, `modules/` | [GPL-2.0-only](LICENSE), like Linux |
| `patches/libcamera-ov5695-sensor-helper.patch` | [LGPL-2.1-or-later](LICENSES/LGPL-2.1-or-later.txt), like the libcamera files it changes |
| `patches/pipewire/device-rotation.hpp` | [MIT](LICENSES/MIT.txt), like PipeWire |

The finished packages also contain Linux, libcamera and PipeWire code under those projects' own licences. Their source is
the original release that the scripts in `scripts/` download, plus the patches here.
