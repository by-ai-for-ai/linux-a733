#!/bin/sh
# Builds Mesa Teflon (etnaviv only) inside debian:12 so libteflon.so runs in Frigate's image (glibc 2.36).
# usage (on the board): docker run --rm -v /var/tmp/mesa-main:/src:ro -v /var/tmp/teflon-deb12:/out debian:12 sh /out/build.sh
set -e
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get install -y -q --no-install-recommends gcc g++ python3 python3-pip python3-venv ninja-build pkg-config \
  libdrm-dev libexpat1-dev zlib1g-dev libzstd-dev bison flex ca-certificates >/dev/null
python3 -m venv /venv && /venv/bin/pip install -q 'meson>=1.7' mako pyyaml packaging pycparser
export PATH=/venv/bin:$PATH
meson setup /tmp/b /src -Dbuildtype=release -Dgallium-drivers=etnaviv -Dvulkan-drivers= -Dteflon=true \
  -Dplatforms= -Dglx=disabled -Degl=disabled -Dgbm=disabled -Dllvm=disabled \
  -Dvalgrind=disabled -Dlibunwind=disabled -Dzstd=enabled -Dexpat=enabled -Dshader-cache=disabled -Dtools= > /out/meson.log 2>&1 || { tail -30 /out/meson.log; exit 1; }
ninja -C /tmp/b src/gallium/targets/teflon/libteflon.so > /out/ninja.log 2>&1 || { tail -30 /out/ninja.log; exit 1; }
cp /tmp/b/src/gallium/targets/teflon/libteflon.so /out/
objdump -T /out/libteflon.so | grep -o 'GLIBC_[0-9.]*' | sort -Vu | tail -1
