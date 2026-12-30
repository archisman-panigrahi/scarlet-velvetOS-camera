# Cameras in Telegram

Telegram Desktop does not find the cameras of the scarlet tablets, although Firefox, Chromium and Snapshot do. The small
library in this folder fixes that. It only runs while Telegram uses a camera, so it costs no battery the rest of the time.

Tested with Telegram 7.5.2 from Flathub on the ASUS CT100 with Debian 13. The cameras already have to work in Snapshot; if
they do not, follow the [main guide](../README.md#how-to-install) first.

## Install

**On a PC** with Docker, build the library. This takes about a minute:

```bash
telegram/build.sh
```

Copy `dist/telegram-camera.tar.gz` to the tablet. **On the tablet**, without `sudo`:

```bash
tar -xzf telegram-camera.tar.gz
./telegram-camera/install.sh
```

Quit Telegram completely, also from the tray, and start it again. The cameras are listed under
**Settings > Advanced > Call settings**.

To remove it: `./telegram-camera/install.sh uninstall`

## Why Telegram finds no camera

There are two ways to reach a camera on Linux:

- **The old way (V4L2):** the program opens a device such as `/dev/video0` and gets finished pictures. USB webcams work like this.
- **The new way (PipeWire):** the program asks PipeWire for a camera. PipeWire uses libcamera, which knows how to control
  the sensor and the image processor.

The tablets' cameras are bare sensors. Without libcamera nobody sets the exposure or puts the parts together, so only the new way
works. Telegram contains code for the new way, but does not use it for cameras. It looks for old webcams and finds none.

## How the library helps

```
 without:   Telegram ──> /dev/video0 ──> no usable camera

 with:      Telegram ──> libpw-v4l2.so ──> PipeWire ──> libcamera ──> camera
```

The library is loaded into Telegram and stands between Telegram and the system. When Telegram opens `/dev/video0`, the library
answers instead, as if it were a webcam. It gets the pictures from PipeWire and hands them over. Telegram does not notice.

It is part of PipeWire, where it is called `pw-v4l2`. Two things are different here:

1. **It is a newer version.** The one in Debian 13 (1.4.2) can hang when it is loaded into other programs. Version 1.6 fixed
   that. Only this one file is newer: your PipeWire stays at 1.4.2.
2. **It turns the picture.** The original ignores how the tablet is held.

### Why not a virtual webcam?

The usual trick is `v4l2loopback`: a fake webcam that another program feeds all the time. That needs an extra kernel module, and
keeping the camera running costs battery. This library does nothing until Telegram opens the camera.

| On the ASUS, 1280x720 at 30 pictures per second | CPU, share of one core |
|---|---|
| Camera not in use | 0%, and the camera is switched off |
| In use, landscape | about 13%, plus about 8% in PipeWire |
| In use, upright | about 25%, plus about 8% in PipeWire |

Telegram's own work, such as compressing the video, comes on top.

## Turning the tablet

| What you do | What others see |
|---|---|
| Start the camera in landscape | A normal wide picture |
| Start the camera while holding the tablet upright | A tall picture, like from a phone |
| Turn the tablet while the camera is on | The picture stays upright, but smaller, with black bars |

The bars are there because Telegram cannot change the picture size while the camera is on. Switch the camera off and on again, and
the picture fills the frame.

How it works: [vt-camera-rotation](../tablet/desktop/vt-camera-rotation) reads the orientation sensor, and the patched camera plugin writes
the rotation on every picture as a label. Firefox and Snapshot read the label themselves. For Telegram, the library reads it and
turns the picture. `vt-camera-rotation off` switches this off here too.

## What install.sh changes

Only two things, both for your own user and only for Telegram:

- It copies the library to `~/.var/app/org.telegram.desktop/camera/`.
- It adds two Flatpak settings: load this library, and allow access to PipeWire. Telegram could already use all devices and
  sound, so this adds little. See them with `flatpak override --user --show org.telegram.desktop`.

Telegram itself is not changed, and its updates do not undo this.

## If something does not work

| Problem | What to do |
|---|---|
| Still no camera in the list | Quit Telegram completely, also from the tray, and start it again. |
| The list is right, but there is no picture or wrong colours | Close other programs that use a camera. Two programs at once can get in each other's way. |
| The picture is sideways | `vt-camera-rotation status` must say that it is on. |
| Telegram does not start any more | `flatpak override --user --reset org.telegram.desktop` removes all your Flatpak settings for Telegram, including these. |

## Limits

- Made for the Flatpak version of Telegram. Other versions are not tested.
- Not tested on the Acer or with Debian 14.
- It may help other programs that only know old webcams, but that is not tested either.

## Files

| File | Content |
|---|---|
| `pipewire-v4l2-rotation.patch` | The change to PipeWire's library: turn the pictures, and find out how the tablet is held when the camera starts |
| `turn-frame.h` | The code that turns a picture |
| `test-turn-frame.c` | Compares that code with a simple reference, pixel by pixel |
| `build.sh` | Builds the library on a PC |
| `install.sh` | Installs or removes it on the tablet |

The library, the patch and the test are under the [MIT licence](../LICENSES/MIT.txt), like PipeWire. The two scripts are GPL-2.0-or-later.
Developed with the help of an AI assistant (Claude).
