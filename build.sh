#!/bin/bash
# build.sh - build Linux 6.18 for Allwinner A733 boards (Orange Pi 4 Pro, Orange Pi Zero 3W, Radxa Cubie A7A)
#            from pinned, verified sources.
#
#   [JOBS=n] ./build.sh   cross-builds on x86-64 (needs gcc-aarch64-linux-gnu) or natively on arm64
#
# Output in ./work/out: arch/arm64/boot/Image, the board DTB, and ./work/modules/lib/modules/<version>.
#
# Sources (all GPL-2.0, fetched at build time and checked):
#   Linux 6.18.65            https://cdn.kernel.org (SHA-256 below)
#   alexcaoys/allwinner-bsp  A733 BSP drivers ported to 6.18, commit 656a550c (pinned)
#   patches/                 this repository: Orange Pi 4 Pro device tree + API fixes for 6.18.46+
#   radxa-pkg/aic8800        AIC8800 WiFi SDIO driver (GPL), commit 5562c254 (pinned)
#   aic8800/                 this repository: its port to Linux 6.18 (aic8800/usb/ = the USB driver)
#
# WiFi/Bluetooth firmware is NOT built or shipped here (it is not GPL); the edk2-a733 Ubuntu images fetch it from
# Orange Pi's public firmware repository on first boot.
#
# SPDX-License-Identifier: GPL-2.0
set -euo pipefail
KVER=6.18.65
KSHA=$(cat "$(dirname "$0")/kernel.sha256")
BSP_URL=https://github.com/alexcaoys/allwinner-bsp.git
BSP_COMMIT=656a550c826787e7e72fae58ca793df9e0988ac8
AIC_URL=https://github.com/radxa-pkg/aic8800.git
AIC_COMMIT=5562c254b0231be34588dc608ec28c4f1d613285
LOCALVERSION=-a733
HERE=$(cd "$(dirname "$0")" && pwd)
W=$HERE/work; mkdir -p "$W"; cd "$W"

ARCH_ARGS=(ARCH=arm64)
[ "$(uname -m)" = aarch64 ] || ARCH_ARGS+=(CROSS_COMPILE=aarch64-linux-gnu-)

echo "== 1. kernel $KVER"
if [ ! -d linux-$KVER ]; then
  [ -f linux-$KVER.tar.xz ] || curl -fL -o linux-$KVER.tar.xz https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-$KVER.tar.xz
  echo "$KSHA  linux-$KVER.tar.xz" | sha256sum -c -
  tar xf linux-$KVER.tar.xz
fi

echo "== 2. allwinner-bsp @ ${BSP_COMMIT:0:8} + our patches"
if [ ! -d allwinner-bsp ]; then
  git clone -q "$BSP_URL" allwinner-bsp
  git -C allwinner-bsp checkout -q "$BSP_COMMIT"
  git -C allwinner-bsp -c user.name=build -c user.email=build@localhost am -q "$HERE"/patches/*.patch
fi
cmp -s "$HERE/dts/sun60i-a733-orangepi-4-pro.dts" allwinner-bsp/configs/linux-6.18/sun60i-a733-orangepi-4-pro.dts || {
  echo "dts/ and patches/ disagree: regenerate one from the other"; exit 1; }
# Board files kept as plain DTS (not patches): Orange Pi Zero 3W (includes the 4 Pro file) and Radxa Cubie A7A (the
# upstream board file plus our clock/model overrides).
BOARD_DTS="sun60i-a733-orangepi-zero3w.dts sun60i-a733-orangepi-zero3w-whisplay.dts sun60i-a733-orangepi-zero4.dts sun60i-a733-cubie-a7a-bya.dts"
for d in $BOARD_DTS; do cp "$HERE/dts/$d" allwinner-bsp/configs/linux-6.18/; done
# Allwinner's SDK generates this header; the drivers only need the version string.
printf '#ifndef __SUNXI_AUTOGEN_H__\n#define __SUNXI_AUTOGEN_H__\n#define AW_BSP_VERSION "allwinner-bsp-%s"\n#endif\n' \
  "$(git -C allwinner-bsp rev-parse --short HEAD)" > allwinner-bsp/include/sunxi-autogen.h

echo "== 3. apply the BSP to the kernel"
K=$W/linux-$KVER
if [ ! -e "$K/bsp" ]; then
  ln -s ../allwinner-bsp "$K/bsp"
  for p in "$K"/bsp/patches/*.patch; do (cd "$K" && patch -s -p1 < "$p"); done
fi
# Orange Pi 4 Pro system changes outside the BSP (kernel-tree patches), applied once.
if [ ! -e "$K/.a733-kpatches" ]; then
  for p in "$HERE"/kpatches/*.patch; do [ -f "$p" ] && (cd "$K" && patch -s -p1 < "$p"); done
  touch "$K/.a733-kpatches"
fi
cp "$K"/bsp/configs/linux-6.18/*.dts* "$K"/arch/arm64/boot/dts/allwinner/
BOARDS="sun60i-a733-orangepi-4-pro sun60i-a733-orangepi-zero3w sun60i-a733-orangepi-zero3w-whisplay sun60i-a733-orangepi-zero4 sun60i-a733-cubie-a7a-bya"
for b in $BOARDS; do
  grep -q "+= $b.dtb" "$K"/arch/arm64/boot/dts/allwinner/Makefile || \
    echo "dtb-\$(CONFIG_ARCH_SUNXI) += $b.dtb" >> "$K"/arch/arm64/boot/dts/allwinner/Makefile
done

echo "== 4. build"
mkdir -p out
[ -f out/.config ] || cp "$K"/bsp/configs/linux-6.18/defconfig out/.config
M=(make -C "$K" O="$W/out" "${ARCH_ARGS[@]}" LOCALVERSION=$LOCALVERSION BSP_TOP="$K/bsp/"
   KBUILD_BUILD_USER=build KBUILD_BUILD_HOST=linux-a733)
# Options of the system that runs today (config-extra.fragment); each line is CONFIG_X=y|m
if [ -f "$HERE/config-extra.fragment" ]; then
  grep -E '^CONFIG_[A-Z0-9_]+=' "$HERE/config-extra.fragment" | while IFS== read -r k v; do
    "$K"/scripts/config --file out/.config --set-val "${k#CONFIG_}" "$v"
  done
fi
"${M[@]}" olddefconfig
"${M[@]}" -j"${JOBS:-$(nproc)}" Image modules dtbs
rm -rf modules
"${M[@]}" INSTALL_MOD_PATH="$W/modules" INSTALL_MOD_STRIP=1 modules_install
KREL=$(cat out/include/config/kernel.release)

echo "== 5. AIC8800 WiFi driver (SDIO) @ ${AIC_COMMIT:0:8} + aic8800/ patches"
if [ ! -d aic8800 ]; then
  git clone -q "$AIC_URL" aic8800
  git -C aic8800 checkout -q "$AIC_COMMIT"
  for p in "$HERE"/aic8800/*.patch; do (cd aic8800/src/SDIO/driver_fw/driver/aic8800 && patch -s -p1 < "$p"); done
fi
AIC=$W/aic8800/src/SDIO/driver_fw/driver/aic8800
# The firmware path is compiled in; the edk2-a733 images keep the AIC8800D80 firmware in /usr/lib/firmware/aic8800d80
# (the driver's default is the Android /vendor/etc/firmware, where WiFi then fails: "aicbt_patch_table_alloc fail").
AICFW=CONFIG_AIC_FW_PATH=/usr/lib/firmware/aic8800d80
"${M[@]}" M="$AIC" CONFIG_AIC8800_BTLPM_SUPPORT=n "$AICFW" -j"${JOBS:-$(nproc)}" modules
"${M[@]}" M="$AIC" CONFIG_AIC8800_BTLPM_SUPPORT=n "$AICFW" INSTALL_MOD_PATH="$W/modules" INSTALL_MOD_STRIP=1 \
  INSTALL_MOD_DIR=updates/aic8800 modules_install

echo "== 5b. AIC8800 WiFi driver (USB, e.g. Radxa Cubie A7A) @ ${AIC_COMMIT:0:8} + aic8800/usb/ patches"
# Same source repository, separate driver tree. Its modules are aic_load_fw (loads the chip firmware over USB, device
# a69c:8d80) and the WiFi driver, built here as aic8800_fdrv_usb because the SDIO driver's module is also called
# aic8800_fdrv. Both load by USB ID, so nothing has to be listed in modules-load.d. The chip firmware is read from
# /lib/firmware/aic8800D80 (the driver's own default; the files are in the same repository under src/USB/driver_fw/fw).
AICU=$W/aic8800/src/USB/driver_fw/drivers/aic8800
if [ ! -f "$AICU/.a733-patched" ]; then
  for p in "$HERE"/aic8800/usb/*.patch; do (cd "$AICU" && patch -s -p1 < "$p"); done
  touch "$AICU/.a733-patched"
fi
"${M[@]}" M="$AICU" AIC_FDRV_NAME=aic8800_fdrv_usb -j"${JOBS:-$(nproc)}" modules
"${M[@]}" M="$AICU" AIC_FDRV_NAME=aic8800_fdrv_usb INSTALL_MOD_PATH="$W/modules" INSTALL_MOD_STRIP=1 \
  INSTALL_MOD_DIR=updates/aic8800-usb modules_install
echo
echo "Built $KREL"
ls -l out/arch/arm64/boot/Image
for b in $BOARDS; do ls -l out/arch/arm64/boot/dts/allwinner/$b.dtb; done
echo "modules: $W/modules/lib/modules/$KREL"
