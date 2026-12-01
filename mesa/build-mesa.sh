#!/bin/sh
# Build and install Mesa 26.3.1 for the Orange Pi 4 Pro (Allwinner A733, PowerVR BXM-4-64) on Ubuntu 26.04.
#
# Result: OpenGL / GLES / EGL / GBM through Zink on the PowerVR Vulkan driver, for every program, with no
# environment variables. GNOME (login screen and session) composites on the GPU.
#
# Installs into /usr/local (ld.so searches it before /usr/lib), next to Ubuntu's Mesa 26.0, which stays
# installed and untouched. Run on the board, as root:   sudo sh build-mesa.sh
# Needs: deb-src enabled, then  apt build-dep mesa ; apt install meson ninja-build glslang-tools
#
# Why each piece is here:
#  * Mesa >= 26.1: first release with a usable PowerVR Vulkan driver for this GPU (36.56.104.183).
#  * patches/0001: the BSP display driver is called "sunxi-drm"; without a dril entry EGL/GBM on the display
#    find no driver. With it they get kmsro, which pairs the display with the GPU (zink on powervr).
#  * patches/0002: Mesa MR !46329 (BXM-4-64 conformant), so no PVR_I_WANT_A_BROKEN_VULKAN_DRIVER is needed.
#  * vulkan-drivers includes "broadcom": Ubuntu's own 26.0 Broadcom Vulkan driver (loaded by every Vulkan
#    program, on any hardware) opens the display device, finds no Broadcom GPU and never closes it. Inside
#    the GNOME login screen it is the first to open the display, so it becomes DRM master for good, logind
#    then refuses the compositor (EBUSY) and GDM shows nothing ("No GPUs found"). Fixed upstream by 26.3;
#    Ubuntu's ICD file names the library without a path, so this build's fixed copy in /usr/local is loaded.
set -eu
VER=26.3.1
SHA=4e4e438eac7b840a9383988cbb7c08dad8041da544b9319fc26d319fa7348961
HERE=$(cd "$(dirname "$0")" && pwd)
W=${WORKDIR:-/var/tmp/mesa-a733}
mkdir -p "$W" && cd "$W"
[ -f mesa-$VER.tar.xz ] || wget -q https://archive.mesa3d.org/mesa-$VER.tar.xz
echo "$SHA  mesa-$VER.tar.xz" | sha256sum -c -
rm -rf mesa-$VER && tar xf mesa-$VER.tar.xz && cd mesa-$VER
for p in "$HERE"/0*.patch; do patch -p1 < "$p"; done

meson setup build --prefix=/usr/local --libdir=lib/aarch64-linux-gnu -Dbuildtype=release \
  -Dvulkan-drivers=imagination,broadcom -Dgallium-drivers=zink,llvmpipe,softpipe \
  -Dplatforms=x11,wayland -Dglx=dri -Degl=enabled -Dgbm=enabled -Dglvnd=enabled \
  -Dopengl=true -Dgles2=enabled -Dgles1=disabled -Dllvm=enabled \
  -Dimagination-srv=false -Dvideo-codecs= -Dbuild-tests=false \
  -Dvalgrind=disabled -Dlibunwind=disabled
# The wayland-protocols 1.49 subproject runs wayland-scanner --strict, which Ubuntu 26.04's scanner (1.24) rejects.
sed -i "/^\t\t\tprog_scanner,$/{n;/'--strict',/d}" subprojects/wayland-protocols-1.49/include/wayland-protocols/meson.build
ninja -C build -j"$(nproc)"
ninja -C build install
# glvnd: prefer this EGL vendor over Ubuntu's (50_mesa.json).
mkdir -p /etc/glvnd/egl_vendor.d
cat > /etc/glvnd/egl_vendor.d/40_mesa_a733.json <<'EOF'
{
  "file_format_version" : "1.0.0",
  "ICD" : { "library_path" : "/usr/local/lib/aarch64-linux-gnu/libEGL_mesa.so.0" }
}
EOF
ldconfig
echo "Mesa $VER installed in /usr/local. Reboot (or restart gdm) to use it."
