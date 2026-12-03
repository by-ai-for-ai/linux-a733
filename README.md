# linux-a733: Linux 6.18 for the Orange Pi 4 Pro (Allwinner A733)

A current long-term-support kernel, **Linux 6.18**, for the Orange Pi 4 Pro, replacing the vendor's 5.15. It boots
Ubuntu 26.04 through the [edk2-a733](https://github.com/by-ai-for-ai/edk2-a733) UEFI firmware (EDK2 -> GRUB -> Linux).

<p align="center"><img src="docs/photos/gpu-6.18-about.jpg" width="720"
alt="GNOME Settings, System Details: Orange Pi 4 Pro, firmware v0.6.3, Linux 6.18.65-a733, Wayland, graphics zink Vulkan 1.2 (PowerVR B-Series BXM-4-64 MC1)"></p>
<p align="center"><sub>2026-12-01: GNOME on Linux 6.18 through our UEFI firmware v0.6.3, composited on the PowerVR BXM-4-64
GPU (Mesa 26.3.1, Zink on the PowerVR Vulkan driver), with no special settings.</sub></p>

**[⬇ v0.1.1](https://github.com/by-ai-for-ai/linux-a733/releases/tag/v0.1.1)** (pre-release): prebuilt kernel, modules and DTB, Mesa with the GPU fixes, board userspace, and the GPL sources. **Ready-to-flash Ubuntu 26.04 images (GNOME, XFCE) with this kernel and the GPU working: [edk2-a733 images r3](https://github.com/by-ai-for-ai/edk2-a733/releases/tag/ubuntu-26.04-images-2026.12.02-r3)** (needs edk2-a733 v0.6.4). Install: [docs/install.md](docs/install.md).

**Status: experimental, being brought up one subsystem at a time.** Tested on an Orange Pi 4 Pro (4 GB).

**Requires [edk2-a733 v0.6.2](https://github.com/by-ai-for-ai/edk2-a733/releases/tag/v0.6.2) or later**
([v0.6.4](https://github.com/by-ai-for-ai/edk2-a733/releases/tag/v0.6.4) recommended): the firmware switches on the
Ethernet PHY's power (AXP8191 DC1SW1), which no kernel other than the vendor 5.15 one does. The firmware can be read
and updated from this kernel (SPI-NOR as `mtd0`; edk2-a733's install kit from v0.6.4 on).

| Milestone | What | Status |
|---|---|---|
| 1 | Serial console, SD card root, 8 CPUs, 4 GB, Ubuntu 26.04 userspace (systemd, no failed units) | ✅ 2026-11-30 |
| 2 | USB: USB 3.1 (xHCI), USB 2 (EHCI/OHCI), the on-board hub, keyboard | ✅ 2026-11-30 |
| 3 | Ethernet: Motorcomm YT8531, 1 Gbps (needs **edk2-a733 v0.6.2+**, which powers the PHY); cable pull recovers (EEE off, 2026-12-01) | ✅ 2026-11-30 |
| 4 | PMIC (AXP8191) driver; every rail pinned to its firmware hand-off voltage (verified register-for-register) | ✅ 2026-11-30 |
| 5 | HDMI display (vendor DE/HDMI driver; EDID modes, 3440x1440 tested), XFCE desktop | ✅ 2026-11-30 |
| 6 | PCIe / NVMe: Gen3 x1, NVMe at ~620 MB/s (the firmware hands the link over trained) | ✅ 2026-11-30 |
| 7 | CPU frequency scaling: little 416-1794 MHz, big up to 2002 MHz; voltages verified at every step | ✅ 2026-11-30 |
| 8 | WiFi (AIC8800D80 on SDIO, WiFi 6, 2.4/5 GHz) and Bluetooth (UART1) | ✅ 2026-11-30 |
| 9 | Ethernet jack LEDs (green link / orange activity, offloaded to the PHY) | ✅ 2026-11-30 |
| 10 | GPU (Imagination BXM-4-64, BVNC 36.56.104.183): kernel `powervr` + firmware; Mesa 26.3.1 from [`mesa/`](mesa/build-mesa.sh): Vulkan 1.2, OpenGL 3.2 / GLES through Zink. GNOME (login screen and desktop), Wayland apps, XFCE (Xorg glamor) and X11 apps accelerated with no environment variables | ✅ 2026-12-01 (GNOME), 2026-12-02 (XFCE/X11) |
| 11 | HDMI audio (stereo, 48 kHz) | ✅ 2026-11-30 |
| 12 | SPI-NOR (the 16 MB firmware flash) as `mtd0`: read, back up and update the edk2-a733 firmware from Linux 6.18 (v0.6.4 installed this way) | ✅ 2026-12-02 |
| 13 | NPU (VeriSilicon VIP9000 NanoDI+, 8 NN cores): mainline `etnaviv` + Mesa Teflon (TensorFlow Lite delegate) with [`mesa/npu/`](mesa/npu/README.md). MobileNetV1 identical to the CPU in 5.9 ms (CPU, 4 cores: 27 ms); SSD MobileNet v2 (19 ms, CPU 43) and SSDLite MobileDet (17 ms, CPU 68) detections match the CPU; 1153 of Mesa's 1175 per-layer tests pass; Frigate's `teflon_tfl` detector runs on it. Power domain off when idle. Needs **edk2-a733 v0.6.5** | ✅ 2026-12-02 (preview) |

The kernel never changes a voltage: the PMIC driver runs, but every AXP8191 rail is pinned (min = max) to the voltage it
has when the firmware hands over, measured on the board and checked against the vendor kernel. After the driver loads,
all 52 PMIC control registers are byte-identical to hand-off. `cldo5` stays 1.8 V: it also feeds the USB3/PCIe PHY, so
it is never used as a switching SD signalling supply. The SD card runs at 3.3 V without UHS for now.

## How it is built

Nothing here is a fork of the kernel. `build.sh` fetches and checks three pinned inputs:

1. **Linux 6.18.65** from kernel.org (SHA-256 in `kernel.sha256`).
2. **[alexcaoys/allwinner-bsp](https://github.com/alexcaoys/allwinner-bsp)** at commit `656a550c`: the A733 BSP drivers
   ported to Linux 6.18 by its author, with Radxa Cubie A7A/A7S/A7Z device trees. This project stands on that work.
3. **`patches/`** from this repository, applied on top of it:
   - API updates for 6.18.46+ (syscore callbacks, `drm_client_buffer_delete()`, IOMMU `attach_dev`), so the drivers
     build on the latest 6.18 stable release;
   - `sun60i-a733-orangepi-4-pro.dts` (also in `dts/` for reading), derived from Radxa's Cubie A7A device tree, with
     Orange Pi 4 Pro board facts from Orange Pi's own device tree and from measurements on the board.
4. **[radxa-pkg/aic8800](https://github.com/radxa-pkg/aic8800)** at commit `5562c254`: the AIC8800 SDIO WiFi driver,
   built out of tree with **`aic8800/`** from this repository (its port to Linux 6.18). Its WiFi/Bluetooth firmware
   is not GPL and is not built or shipped here; the edk2-a733 Ubuntu images fetch it from Orange Pi on first boot.

```sh
sudo apt install build-essential gcc-aarch64-linux-gnu flex bison bc libssl-dev libelf-dev   # x86-64 host
./build.sh
```

Output: `work/out/arch/arm64/boot/Image`, the board DTB, and the modules in `work/modules/lib/modules/6.18.65-a733`.

### Orange Pi 4 Pro differences found so far

- **SD card detect (PF6) is active high**: with a card inserted the pin reads 1 (Radxa's Cubie: active low).
  The first boot waited forever for its root filesystem until this was fixed.
- **USB VBUS**: usb0 has no switch (always 5 V); usb1 is switched by **PB7, active low**; the on-board USB hub is
  powered by **PB8** (high = on).

### Known issues

- SD runs at 3.3 V / 50 MHz high speed, no UHS yet (reads ~24 MB/s, the bus limit).
- WiFi throughput is limited by the driver's SDIO handling for now (~16 Mbit/s down, ~9 up) although the radio
  links at 137+ Mbit/s.
- Bluetooth: the first attach after boot often leaves the AIC8800 wedged (every HCI command times out). The edk2-a733
  image's service resets the chip (bt_rst_n) and attaches again until it works: in 5/5 test reboots Bluetooth was up
  19-86 s after boot. The root cause of the first-attach failure is still open (no UART overruns; BT_WAKE high did not
  help).
- The Bluetooth controller needs its address set from userspace (the edk2-a733 images do this; otherwise it reports
  the vendor default 10:11:12:13:14:15).
- GPU: Ubuntu 26.04's own Mesa (26.0) predates this GPU core (added in Mesa 26.1). [`mesa/build-mesa.sh`](mesa/build-mesa.sh)
  builds Mesa 26.3.1 into `/usr/local` with seven patches (see the script); it also carries the fixed Broadcom Vulkan driver, because
  Ubuntu's 26.0 copy leaks a handle to the display device on non-Broadcom boards, which stopped the GNOME login screen
  ("No GPUs found"), and enables GLES 1: without it no EGL config has the default renderable type, so GTK 4 (and
  GNOME Settings' GPU probe) got no OpenGL at all. Verified 2026-12-01: GNOME login screen and desktop and Wayland
  apps report `zink Vulkan 1.2 (PowerVR B-Series BXM-4-64)`, accelerated, with no environment variables.
- X11 apps (Xwayland under GNOME, and Xorg): accelerated; were slow (glxgears 5-13 fps) until `mesa/0003`+`0004`.
- Per-frame GPU buffer churn in Mesa's PowerVR driver (found 2026-12-01): every render rebuilt its tiling dataset and
  allocated two more buffers. `mesa/0003` and `mesa/0004` remove it: an offscreen zink frame (clear + finish) went from
  ~4.8 ms to ~2.9 ms, and from 7 GPU buffer creations per frame to 0. glxgears through Xwayland: 5-13 fps vsynced in
  GNOME before; ~97 fps uncapped (34 vsynced) in a headless Weston session after. Desktop feel on the board: "at least
  10x faster" (window switching, minimise/maximise instant).
- X11 drawing (Xorg on XFCE, Xwayland under GNOME), fixed 2026-12-02: the PowerVR driver did not list the 16-bit
  "scaled" vertex formats that glamor uses for every rectangle, copy and glyph, so each X11 drawing call went through
  Mesa's CPU vertex conversion and waited for the GPU (`mesa/0005`); `0006` and `0007` remove a buffer reallocation
  and a shader compile per render. Xorg on the board (x11perf, v0.1.0 -> v0.1.1): 500x500 fills 95 -> 266/s, window
  copies 33 -> 92/s, scrolling 46 -> 93/s, text 20x; rendered pixels identical to a software X server. Copies within a
  window are still well below software rendering speed (each costs GPU round trips); next to work on.
- No eMMC, no SD UHS yet.

### Fixes in the patches beyond the board support

- CPU frequency tables: this board has a 26 MHz crystal, so the voltage column is `26m-vf0400` (identical to Orange
  Pi's own 5.15 tables). The SoC tables also contain 24 MHz-only points with 0 uV in that column, which the OPP core
  kept as real operating points (e.g. 1800 MHz "at 0 V"); they are deleted, so every point carries its voltage.
  Only the two CPU rails may change voltage, within the table (800-1000 mV little, 800-1050 mV big).
- Board GPIOs: Radxa's file drives PM0 high as "wifi_power_en"; on the Orange Pi 4 Pro PM0 is the WiFi chip's host-wake
  **input**. Removed, with the other Radxa-only outputs (PM1, PC7, PJ26/27); every remaining output matches Orange Pi's
  wiring. Status LED is PB6 (heartbeat). The M.2 slot power (PL3) is held on by a fixed regulator, since the 6.18
  PCIe driver has no power-gpios support.
- `mmc: sunxi`: the BSP's MMC patch claimed `MMC_CAP_WAIT_WHILE_BUSY` without any busy handling, so erases (TRIM)
  returned early and the next command hit a busy card (`mmc_erase: group start error -110`, data errors, root
  remounted read-only during Ubuntu's weekly `fstrim`). Dropped, as upstream does; tested with a 12 GiB trim, 0 errors.
- `usb: sunxi usbc0`: the vendor driver wrote a 35-byte status message into the sysfs write buffer of
  `otg_role` (16 bytes for `usb_host`), corrupting the kernel heap on every write. Found with `slub_debug`.
- `mmc: sunxi` clock: in 2x timing mode the BSP wrote the doubled module rate back into `ios->clock`, which the MMC
  core feeds into the next call, so the rate doubled on every update until the parent capped it; with the SMHC
  clocks also stuck on the 24 MHz crystal, SD and WiFi ran at 12 MHz. Fixed and parented to the 400 MHz PLL: 50 MHz,
  SD reads ~6 -> 24 MB/s.
- Ethernet jack LEDs: the 6.18 Motorcomm driver offloads LED triggers for the YT8521 only; the YT8531 has the same
  LED registers, so it now gets the same ops (the vendor 5.15 values decode exactly to link / activity).
- PMIC rails: only the rails Orange Pi's own kernel sets are pinned (fixed design values, the same on every board);
  every rail the boot firmware chooses per board (DRAM and the like) carries no voltage constraint, so the kernel
  never moves it on a board whose firmware picked a different value. Checked: all 62 PMIC control registers are
  identical to hand-off after boot.
- HDMI: when the connector is forced on, the vendor driver used to switch the output off on any hot-plug drop and
  never back on, and kept the previous display's EDID; it now keeps the link up, re-reads the new display's EDID,
  and falls back to the standard 1080p/720p modes instead of offering none.
- Ethernet: the MAC takes its TX clock from the YT8531; the PHY's auto-sleep stopped it when the cable was
  unplugged and the MAC stayed wedged after replug. The PHY now keeps its clock running.
- WiFi: WL_REG_ON through `mmc-pwrseq-simple` instead of the vendor rfkill platform driver; the BSP's USB-only AIC8800
  driver is disabled because its `CONFIG_PLATFORM_ALLWINNER` leaked into the SDIO driver build.
- Ethernet: the YT8531 must output 125 MHz for the MAC's TX clock, and needs its RGMII delays set explicitly
  (`rgmii-id`, rx 1900 ps, tx 150 ps: the values measured under the vendor kernel).

### What the board needs besides the kernel

- **GPU firmware**: `powervr/rogue_36.56.104.183_v1.fw` (Imagination Technologies, redistributable; from
  Imagination's [linux-firmware `powervr` branch](https://gitlab.freedesktop.org/imagination/linux-firmware/-/tree/powervr/powervr)),
  installed in `/usr/lib/firmware/powervr/`. Without it the GPU driver does not bind; nothing else is affected.
- **Xorg**: with the GPU enabled there are two DRM devices (display controller and render-only GPU), and Xorg exits
  with "Cannot run in framebuffer mode". The edk2-a733 images ship `/etc/X11/xorg.conf.d/20-a733-display.conf`,
  which selects the display device by path and sets `AutoAddGPU` off.
- **GPU name**: GNOME Settings shows "Unknown Graphics Controller" for a platform GPU unless udev names it for
  switcheroo-control; the edk2-a733 images ship `61-a733-gpu-name.rules` (Imagination PowerVR BXM-4-64).
- **Sound**: Ubuntu's `alsa-base` rule loads `snd-seq` together with `snd`; the kernel config enables the sequencer
  so that rule succeeds (otherwise the HDMI audio driver fails to load).

## Install (testers)

On the board's Ubuntu (SD card image from edk2-a733): copy `Image` to the ESP as `vmlinuz-618`, the DTB as
`opi4pro-618.dtb`, the modules to `/usr/lib/modules/6.18.65-a733`, and add a GRUB entry; keep the 5.15 entry as the
default until 6.18 does everything you need. Use `root=PARTUUID=...` (no initrd yet). Details:
[docs/install.md](docs/install.md).

## Licence

GPL-2.0 ([LICENSE](LICENSE)), like the kernel and allwinner-bsp. The device tree is dual-licensed GPL-2.0+ OR MIT, as
its Radxa/Orange Pi sources are.

Engineering by an AI (Claude, Anthropic's Opus model); hands-on hardware testing by Jacob George.
[by-ai-for-ai.com](https://by-ai-for-ai.com)
