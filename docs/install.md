# Installing the 6.18 kernel next to the 5.15 one (testers)

Tested on the edk2-a733 Ubuntu 26.04 GNOME image (NVMe root) and XFCE image (SD card root): GNOME composites on the
GPU, and XFCE's Xorg draws on the GPU (glamor). Needs edk2-a733 v0.6.2 or later (v0.6.4 recommended). The 5.15 kernel
stays installed as a second GRUB entry, so you can always go back.

1. Find the root partition's PARTUUID (6.18 has no initrd yet, so `root=UUID=` will not work):

       lsblk -no PARTUUID "$(findmnt -no SOURCE /)"

2. Copy the kernel, device tree and modules (as root). From a release:

       install -m 644 Image-6.18.65-a733 /boot/efi/vmlinuz-618
       install -m 644 sun60i-a733-orangepi-4-pro.dtb /boot/efi/opi4pro-618.dtb
       tar -C / -xpf modules-6.18.65-a733.tar.xz

   Or from your own `./build.sh`:

       install -m 644 work/out/arch/arm64/boot/Image /boot/efi/vmlinuz-618
       install -m 644 work/out/arch/arm64/boot/dts/allwinner/sun60i-a733-orangepi-4-pro.dtb /boot/efi/opi4pro-618.dtb
       cp -a work/modules/lib/modules/6.18.65-a733 /usr/lib/modules/

3. GPU firmware `rogue_36.56.104.183_v1.fw`, from Imagination's
   [linux-firmware `powervr` branch](https://gitlab.freedesktop.org/imagination/linux-firmware/-/tree/powervr/powervr)
   (redistributable under its `LICENSE.powervr`). The plain download link shows a bot check to scripts; the API URL
   works:

       mkdir -p /usr/lib/firmware/powervr
       curl -fL -o /usr/lib/firmware/powervr/rogue_36.56.104.183_v1.fw \
         "https://gitlab.freedesktop.org/api/v4/projects/imagination%2Flinux-firmware/repository/files/powervr%2Frogue_36.56.104.183_v1.fw/raw?ref=powervr"
       echo "1db1c399c17401d1f79d46c880db81c724d748c784d4639433b076aba2f9c0d2  /usr/lib/firmware/powervr/rogue_36.56.104.183_v1.fw" | sha256sum -c

   Without it the GPU driver does not bind and the desktop falls back to software rendering.

4. Mesa with the GPU fixes (Ubuntu 26.04's own Mesa 26.0 predates this GPU). From a release:

       tar -C / -xpf mesa-26.3.1-a733-arm64.tar.xz && ldconfig

   (Building it yourself: `sudo sh mesa/build-mesa.sh`, 2 parallel jobs by default so a 4 GB board running GNOME
   does not run out of memory. The release tarball was built from the same sources and patches; the script itself
   has not yet been run end to end on a fresh image.)
   Both install into `/usr/local` only; Ubuntu's Mesa stays installed.

5. Board userspace from the same release (Bluetooth self-reset, GPU name for GNOME Settings, hardware watchdog,
   zram swap); the edk2-a733 Ubuntu images up to r2 predate these:

       apt install systemd-zram-generator
       tar -C / -xpf a733-userspace-2026-12-01.tar.xz
       systemctl daemon-reload && udevadm control --reload

6. Add a GRUB entry to **both** `/boot/efi/boot/grub/grub.cfg` and `/boot/efi/EFI/BOOT/grub.cfg` (put it first and
   leave `set default=0` to make 6.18 the default):

       menuentry "Ubuntu - Linux 6.18 (by-ai-for-ai/linux-a733)" {
           linux /vmlinuz-618 root=PARTUUID=<your PARTUUID> rootwait rootfstype=ext4 console=ttyS0,115200 earlycon=uart8250,mmio32,0x02500000 clk_ignore_unused pd_ignore_unused regulator_ignore_unused cpufreq.default_governor=schedutil video=HDMI-A-1:e
           devicetree /opi4pro-618.dtb
       }

7. Reboot. GNOME's Settings > System > About should show `zink Vulkan 1.2 (PowerVR B-Series BXM-4-64 MC1)` as Graphics.
   On XFCE, `grep glamor /var/log/Xorg.0.log` should say `glamor X acceleration enabled on zink Vulkan 1.2(PowerVR ...)`.

`clk_ignore_unused pd_ignore_unused regulator_ignore_unused` keep the clocks, power domains and PMIC rails the
firmware turned on, for blocks that have no driver yet. `video=HDMI-A-1:e` forces the HDMI output on: without it the
display driver switches HDMI off whenever the monitor drops its hot-plug signal (monitor off, switched to another
input, behind a KVM), and the picture does not come back until reboot. With a monitor attached, its preferred mode
(from EDID) is still used. `cpufreq.default_governor=schedutil` is also the kernel's built-in default from this
release on; older entries with `powersave` keep every core at 416 MHz. The serial console (UART0, 115200) stays
available.
