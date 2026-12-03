# NPU: Mesa Teflon for the A733 (VIP9000 NanoDI+)

Patches against Mesa main `3978c34` (the Allwinner hardware database landed in main after 26.3.1).
Build Mesa with `-Dgallium-drivers=etnaviv -Dvulkan-drivers= -Dteflon=true` and load
`libteflon.so` as a TensorFlow Lite external delegate. Kernel side: `patches/0026` (etnaviv hwdb
entry, NPU enabled in the device tree). Firmware: edk2-a733 v0.6.5 or later, which hands the NPU
its on-chip SRAM at boot; without it every NPU job hangs.

| Patch | From | What |
|---|---|---|
| 0001-0005 | BayLibre (Phong LE), Mesa MRs !46509, !46510 | V8 SRAM caching, float post-multiplier shift, native depthwise stride 2, SAME padding |
| 0006 | ours | Layout conversions on the CPU (this NPU has no TP engine) |
| 0007 | ours | Y strides are channel-plane strides on this core |
| 0008 | ours | 3-row tiles for 1x1 convolutions (4 rows hang some of them) |
| 0009 | ours | Native stride 2 for all convolutions |
| 0010 | ours | Fix-up for combining !46509 and !46510 |
| 0011-0012 | ours | Keep TP-only operations and planes over 64 K pixels on the CPU |
| 0013 | BayLibre, Mesa MR !46899 | Output layout conversion |
| 0014 | ours | Let TensorFlow Lite run reshapes (fixes the SSD/MobileDet detections) |
| 0015 | ours | CPU layout conversions staged in cached memory (22 ms -> 3.4 ms on SSD's input) |
| 0016 | ours | Subgraph inputs transposed straight from the caller's tensor, in L1-sized blocks |
| 0017 | ours | Additions as plain 1x1 convolutions on this core (MobileDet 67 -> 20 ms) |

How the A733-specific fields were found (from the vendor driver's register capture and on-board
experiments, no vendor code): [`../../docs/npu.md`](../../docs/npu.md).

Status: preview. Results match the CPU, and the NPU is much faster than the 4 CPU cores:
MobileNetV1 5.9 ms (CPU 27 ms), SSD MobileNet v2 19 ms (CPU 43 ms), SSDLite MobileDet 17 ms (CPU 68 ms).

## Frigate

Frigate's `teflon_tfl` detector works with this delegate; its default model is SSDLite MobileDet.
Frigate's image is Debian 12, so build `libteflon.so` there ([`build-teflon-deb12.sh`](build-teflon-deb12.sh))
and mount it over the image's copy:

```
docker run ... --device /dev/dri/renderD129 --device /dev/dri/card2 \
  -v /path/libteflon.so:/usr/lib/teflon/libteflon.so:ro ghcr.io/blakeblackshear/frigate:stable
```
```yaml
detectors:
  npu:
    type: teflon_tfl
```
Tested 2026-12-02 with one 720x480 camera: about 39 ms per inference inside Frigate, 10 detections/s.
Check which DRM nodes are the NPU on your system (`ls -l /dev/dri/by-path/`, the `etnaviv` entries).
