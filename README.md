# linux-a733: Linux 6.18 for the Orange Pi 4 Pro (Allwinner A733)

A current long-term-support kernel, **Linux 6.18**, for the Orange Pi 4 Pro, replacing the vendor's 5.15. It boots
Ubuntu 26.04 through the [edk2-a733](https://github.com/by-ai-for-ai/edk2-a733) UEFI firmware (EDK2 -> GRUB -> Linux).

**Status: experimental, being brought up one subsystem at a time.** Tested on an Orange Pi 4 Pro (4 GB).

**Requires [edk2-a733 v0.6.2](https://github.com/by-ai-for-ai/edk2-a733/releases/tag/v0.6.2) or later**: the firmware
switches on the Ethernet PHY's power (AXP8191 DC1SW1), which no kernel other than the vendor 5.15 one does.

| Milestone | What | Status |
|---|---|---|
| 1 | Serial console, SD card root, 8 CPUs, 4 GB, Ubuntu 26.04 userspace (systemd, no failed units) | ✅ 2026-11-30 |
| 2 | USB: USB 3.1 (xHCI), USB 2 (EHCI/OHCI), the on-board hub, keyboard | ✅ 2026-11-30 |
| 3 | Ethernet: Motorcomm YT8531, 1 Gbps (needs **edk2-a733 v0.6.2+**, which powers the PHY) | ✅ 2026-11-30 |
| 4 | PMIC (AXP8191) driver; every rail pinned to its firmware hand-off voltage (verified register-for-register) | ✅ 2026-11-30 |
| 5 | HDMI / display, GPU | planned |
| 6 | PCIe / NVMe: Gen3 x1, NVMe at ~620 MB/s (the firmware hands the link over trained) | ✅ 2026-11-30 |
| 7 | CPU frequency scaling: little 416-1794 MHz, big up to 2002 MHz; voltages verified at every step | ✅ 2026-11-30 |
| 8 | WiFi / Bluetooth (AIC8800) | planned |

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

- No display or WiFi/Bluetooth yet (see the milestones).
- SD runs at 3.3 V / 50 MHz without UHS until the PMIC milestone (writes ~5 MB/s).
- The Ethernet jack shows one LED instead of two (the vendor driver programs the YT8531 LED registers).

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
- Ethernet: the YT8531 must output 125 MHz for the MAC's TX clock, and needs its RGMII delays set explicitly
  (`rgmii-id`, rx 1900 ps, tx 150 ps: the values measured under the vendor kernel).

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
