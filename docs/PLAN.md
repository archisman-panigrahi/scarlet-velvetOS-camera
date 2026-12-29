# Camera on google-scarlet tablets with velvetOS

Test tablet: ASUS Chromebook Tablet CT100 (HWID `DUMO`, scarlet sku0), not the Acer Tab 10 (dru).
Both use the same camera nodes from rk3399-gru-scarlet.dtsi. Kernel 6.12.12-stb-cbg+, `ssh linux@changeme`.

## What was established (2026-12-29)

- SoC is Rockchip RK3399 (ISP: mainline `rkisp1`), not MediaTek. The mt8183-isp50 port does not apply.
- Rear camera `ov5695` (i2c 0x36, 2 lanes), front camera `ov2685` (i2c 0x3c, 1 lane), both on `isp0`.
- The DTBs in the released 6.18.66-stb-cbg+ kernel already contain both sensors, isp0 and
  mipi-dphy-rx0, all enabled. No device tree work is expected.
- That kernel's config leaves four drivers off. This is the kernel-side gap:
  - `CONFIG_VIDEO_ROCKCHIP_ISP1`
  - `CONFIG_PHY_ROCKCHIP_DPHY_RX0`
  - `CONFIG_VIDEO_OV5695`
  - `CONFIG_VIDEO_OV2685`
- Everything they depend on is already in that kernel, and it has no MODVERSIONS or module signing.
  Matching modules can therefore be tried on the stock kernel without flashing.
- libcamera (0.4.0 in trixie, 0.8.0 in trixie-backports) has the ov2685 sensor helper but not the ov5695
  one. Without it the rkisp1 IPA refuses the rear camera. Unmerged 2023 patch:
  https://patchwork.libcamera.org/patch/18314/
  Its gain step (1/128) was questioned in review; 1/16 was suggested. Test both readings in step 6.
- Same tablet on postmarketOS (pmaports issue 2214): the front camera gives a recognizable picture with
  poor colour and contrast; the rear one fails with "Failed to create camera sensor helper for ov5695".
- `vtinstall` clones the running system to another disk and WIPES that disk. It is not for kernels.
  Kernels use `vtbuild`, `vttest` (one trial boot from KERN-B), `vtflash` (permanent, KERN-A).

## Steps

- [x] 0. Access: SSH key and sudo on the tablet.
- [x] 1. Read-only survey: kernel, config, DTB in use, partitions, /boot space, velvet-tools config,
      libcamera and pipewire versions. (6.12.12 has the same gap, so tested on it without upgrading.)
- [x] 2. PC: Debian 13 container with cross gcc 14.2, linux-stable at the tablet's exact version, velvet
      patches and config, plus the four options as modules.
- [x] 3. Copy only the four .ko files over and load them. Nothing is flashed. Check dmesg, media-ctl.
- [x] 4. Raw capture from each sensor with v4l2-ctl (no libcamera). Proves the hardware path.
- [x] 5. Front camera with stock libcamera (`cam -l`, then capture).
- [x] 6. PC: arm64 libcamera with the ov5695 helper added. Rear camera.
      Done: private build in ~/camera-work/libcamera streams from the rear camera (gain step 1/16).
      Installed as 0.4.0-7+scarlet1 packages (`build/build-libcamera-debs.sh`, output in `build/debs`).
- [ ] 7. PipeWire and apps (GNOME Snapshot, browser), rotation, image quality.
- [ ] 8. Full kernel package with the options on, set `flash=manual`, then vtbuild, vttest, reboot,
      and vtflash only after a good boot.
- [ ] 9. Contribute: four config lines to hexdump0815/linux-mainline-and-mali-generic-stable-kernel
      (`misc.cbg/options/additional-options-special.cfg`), notes to velvet-os/imagebuilder
      (`systems/chromebook_gru/readme.md`), results on issue #391. Disclose AI assistance.

## Results so far

- Four modules built for 6.12.12-stb-cbg+ (`build/build-modules.sh`), config otherwise unchanged. Loaded with
  insmod from ~/camera-work on the tablet; gone after a reboot.
- Both sensors detected; colour bars correct at 2592x1944 and 1600x1200, 30 fps (`tools/capture-raw.sh`).
- Front camera gives a good photo with Debian's libcamera 0.4.0 (`captures/front.png`), 30 fps.
- Rear camera works with `patches/libcamera-0.4.0-ov5695-sensor-helper.patch`; run it on the tablet with
  `~/camera-work/cam-patched.sh -l`. Build: `build/build-libcamera.sh`.
- Real photos from both cameras at full resolution: `captures/photos/`.
- Installed on the tablet: patched libcamera debs, libspa-0.2-libcamera, gnome-snapshot. PipeWire lists both cameras.
  Undo: `sudo apt install --allow-downgrades libcamera0.4=0.4.0-7 libcamera-ipa=0.4.0-7 libcamera-tools=0.4.0-7
  libcamera-v4l2=0.4.0-7 gstreamer1.0-libcamera=0.4.0-7`
- Open: rear binned mode reports 33 ms exposure at 58 fps, which cannot both be right (see ov5695.c timings).
- Open: neither sensor reports location or rotation (no `orientation`/`rotation` in the device tree, and the
  ov5695 driver would not pass them on). Apps cannot tell front from rear yet.
- Open: one "irq delay is too long, buffers might not be in sync" kernel warning (WARN_ONCE, so later
  occurrences are silent; the driver counts them in debugfs). Check the count in longer runs.

## Cleanup when finished

- On the tablet: `sudo rm /etc/sudoers.d/camera-work`, and remove ~/camera-work.

## Safety

- The tablet has velvet-tools `flash=auto`: vtbuild flashes by itself. Set `flash=manual` before step 8.

- Keep a known-good kernel in KERN-A until a new one has booted. Keep a bootable velvetOS SD/USB at hand.
- Do not suspend the tablet (known touchscreen failure, imagebuilder issue #346).
