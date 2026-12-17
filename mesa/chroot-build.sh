#!/bin/bash
# chroot-build.sh SUITE WORKDIR : build Mesa 26.3.1 + the patches in this folder for an arm64 Ubuntu/Debian release in a chroot
# (qemu-user on x86-64); output: WORKDIR/mesa-26.3.1-a733-SUITE-arm64.tar.xz with /usr/local and /etc/glvnd (what the edk2-a733 images unpack).
# Used for the Ubuntu 26.04 (resolute) build in the Ubuntu server r8 image. Run as root.
set -eu
SUITE=${1:?usage: chroot-build.sh SUITE WORKDIR}; W=${2:?}; R=$W/root; HERE=$(dirname "$(readlink -f "$0")")
trap 'umount $R/proc $R/dev/pts $R/dev 2>/dev/null || true' EXIT
# the build machine's /dev is bind-mounted below $R while building: never delete $R with anything still mounted there
if grep -q " $(readlink -f $R 2>/dev/null || echo $R)/" /proc/mounts; then echo "still mounted below $R"; exit 1; fi
if [ ! -f $W/root.ok ]; then
  rm -rf --one-file-system $R
  mmdebstrap --arch=arm64 --variant=buildd --components=main,universe --keyring=/usr/share/keyrings/ubuntu-archive-keyring.gpg \
    --include=ca-certificates,wget,xz-utils,meson,ninja-build,glslang-tools,pkgconf,patch $SUITE $R http://ports.ubuntu.com/ubuntu-ports
  echo "deb-src http://ports.ubuntu.com/ubuntu-ports $SUITE main universe" >> $R/etc/apt/sources.list
  touch $W/root.ok
fi
mount --bind /dev $R/dev; mount --bind /dev/pts $R/dev/pts; mount -t proc proc $R/proc
cp /etc/resolv.conf $R/etc/resolv.conf
rm -rf $R/src && mkdir -p $R/src && cp $HERE/build-mesa.sh $HERE/0*.patch $R/src/
chroot $R /bin/bash -c 'export DEBIAN_FRONTEND=noninteractive LC_ALL=C; apt-get update -q && apt-get build-dep -y -q mesa && meson --version && cd /src && JOBS=14 sh build-mesa.sh'
tar -C $R --owner=0 --group=0 -cJf $W/mesa-26.3.1-a733-$SUITE-arm64.tar.xz usr/local etc/glvnd/egl_vendor.d/40_mesa_a733.json
sha256sum $W/*.tar.xz
