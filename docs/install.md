# Installing the 6.18 kernel next to the 5.15 one (testers)

Tested on the edk2-a733 Ubuntu 26.04 SD card image. The 5.15 kernel stays the default; 6.18 is a second GRUB entry.

1. Find the root partition's PARTUUID (6.18 has no initrd yet, so `root=UUID=` will not work):

       lsblk -no PARTUUID "$(findmnt -no SOURCE /)"

2. Copy the build output (as root):

       install -m 644 work/out/arch/arm64/boot/Image /boot/efi/vmlinuz-618
       install -m 644 work/out/arch/arm64/boot/dts/allwinner/sun60i-a733-orangepi-4-pro.dtb /boot/efi/opi4pro-618.dtb
       cp -a work/modules/lib/modules/6.18.65-a733 /usr/lib/modules/

3. Append to **both** `/boot/efi/boot/grub/grub.cfg` and `/boot/efi/EFI/BOOT/grub.cfg`:

       menuentry "Linux 6.18 (experimental)" {
           linux /vmlinuz-618 root=PARTUUID=<your PARTUUID> rootwait rootfstype=ext4 console=ttyS0,115200 earlycon=uart8250,mmio32,0x02500000 clk_ignore_unused pd_ignore_unused regulator_ignore_unused video=HDMI-A-1:e
           devicetree /opi4pro-618.dtb
       }

4. Reboot, press F11 for the boot menu, choose the SD card, then pick the 6.18 entry in GRUB.

`clk_ignore_unused pd_ignore_unused regulator_ignore_unused` keep the clocks, power domains and PMIC rails the
firmware turned on, for blocks that have no driver yet. `video=HDMI-A-1:e` forces the HDMI output on: without it the
display driver switches HDMI off whenever the monitor drops its hot-plug signal (monitor off, switched to another
input, behind a KVM), and the picture does not come back until reboot. With a monitor attached, its preferred mode
(from EDID) is still used. The serial console (UART0, 115200) stays available.
