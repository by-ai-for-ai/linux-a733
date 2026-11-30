# linux-a733: Linux 6.18 for the Orange Pi 4 Pro (Allwinner A733)

A current long-term-support kernel, **Linux 6.18**, for the Orange Pi 4 Pro, replacing the vendor's 5.15. It boots
Ubuntu 26.04 through the [edk2-a733](https://github.com/by-ai-for-ai/edk2-a733) UEFI firmware (EDK2 -> GRUB -> Linux).

**Status: experimental, being brought up one subsystem at a time.** Tested on an Orange Pi 4 Pro (4 GB).

| Milestone | What | Status |
|---|---|---|
| 1 | Serial console, SD card root, 8 CPUs, 4 GB, Ubuntu 26.04 userspace (systemd, no failed units) | ✅ 2026-11-30 |
| 2 | USB: USB 3.1 (xHCI), USB 2 (EHCI/OHCI), the on-board hub, keyboard | ✅ 2026-11-30 |
| 3 | Ethernet | next |
| 4 | PMIC (AXP8191) with rail settings matched to the vendor kernel's live values | planned |
| 5 | HDMI / display, GPU | planned |
| 6 | PCIe / NVMe | planned |
| 7 | WiFi / Bluetooth (AIC8800), CPU frequency scaling | planned |

Until the PMIC milestone, the kernel never changes a voltage: the device tree describes the rails the firmware already
turned on as fixed regulators, and the SD card runs without UHS (no 1.8 V switch).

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
