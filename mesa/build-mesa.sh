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
#  * patches/0003 + 0004: the PowerVR driver rebuilt its render-target dataset (~7 GPU buffers) for every dynamic
#    render, and allocated + freed a command-stream and an SPM-state buffer per render. Through zink that is every
#    frame. 0003 pools datasets, 0004 reuses small CPU-mapped buffers (zeroed). Offscreen frame cost on the BXM-4-64:
#    4.77 -> 2.88 ms, GPU buffer creations per frame 7 -> 0.
#  * patches/0005: the PowerVR driver did not list the 8/16-bit USCALED/SSCALED vertex formats (its vertex fetch
#    already converts them). OpenGL GL_SHORT/GL_BYTE attributes are these formats, and Xorg's glamor draws every
#    rectangle, copy and glyph with GL_SHORT positions: each X11 drawing call went through Mesa's CPU vertex
#    conversion, which waited for the GPU. Text drawing 20x faster, fills 2.5x (Xorg/XFCE and Xwayland).
#  * patches/0006: keep the partial-render scratch buffer when a later render needs a smaller one, instead of
#    freeing and reallocating it whenever consecutive renders differ in size (every glamor copy did).
#  * patches/0009 - 0012: GPU timestamps (timestampComputeAndGraphics, VK_QUERY_TYPE_TIMESTAMP). Mesa 26.3.1 hard-codes
#    timestampComputeAndGraphics = false, and gnome-remote-desktop 50 skips a Vulkan device without it
#    (grd-hwaccel-vulkan.c, "Could not find proper device"). The driver reports timestamps only when the kernel has
#    DRM_IOCTL_PVR_CREATE_TIMESTAMP_BO: kernel patch kpatches/0002 (drm/imagination) is required.
#  * patches/0013 - 0015: another of the checks gnome-remote-desktop makes before it uses a Vulkan device,
#    shaderZeroInitializeWorkgroupMemory: 0013 splits 64-bit buffer/global accesses (needs pco_mem_access_size_align_cb,
#    absent in 26.3.1), 0014 splits 64-bit shared memory accesses and sets the feature, 0015 lists the extension name
#    VK_KHR_zero_initialize_workgroup_memory.
#  * RDP also needs the kernel patch patches/0032 (sunxi-drm advertises DRM syncobj timeline): without it mutter does not
#    offer explicit-sync screen-cast buffers, gnome-remote-desktop requires them, and the client shows a white rectangle.
#  * patches/0007: cache the compiled tile-init (load-op) shaders; they were compiled by the full shader
#    compiler on every vkCmdBeginRendering. Offscreen frame cost 3.2 -> 2.8 ms.
#  * gles1 enabled: without it no EGL config carries EGL_OPENGL_ES_BIT, the default EGL_RENDERABLE_TYPE of
#    eglChooseConfig, so programs that don't ask for a renderable type (GTK 4, hence GNOME Settings' renderer
#    probe and every GTK 4 app's GL renderer) get "No EGL configuration available".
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
  -Dopengl=true -Dgles2=enabled -Dgles1=enabled -Dllvm=enabled \
  -Dimagination-srv=false -Dvideo-codecs= -Dbuild-tests=false \
  -Dvalgrind=disabled -Dlibunwind=disabled
# The wayland-protocols 1.49 subproject runs wayland-scanner --strict, which Ubuntu 26.04's scanner (1.24) rejects.
WPM=subprojects/wayland-protocols-1.49/include/wayland-protocols/meson.build
if [ -f "$WPM" ]; then sed -i "/^\t\t\tprog_scanner,$/{n;/'--strict',/d}" "$WPM"; fi
# 2 jobs by default: with -j8 the C++/LLVM units exhausted a 4 GB board running GNOME (the OOM killer ended the
# desktop session). Override with JOBS=n on boards with more memory or when nothing else is running.
ninja -C build -j"${JOBS:-2}"
ninja -C build install
# Ubuntu's ICD files (/usr/share/vulkan/icd.d) name the libraries without a path, so they already load these
# copies from /usr/local; the absolute-path ICD files installed here would make every Vulkan device appear twice.
rm -f /usr/local/share/vulkan/icd.d/powervr_mesa_icd.*.json /usr/local/share/vulkan/icd.d/broadcom_icd.*.json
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
