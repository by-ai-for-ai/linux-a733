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
| 0008 | ours | 3-row tiles (4 rows hang some 1x1 convolutions) |
| 0009 | ours | Native stride 2 for all convolutions |
| 0010 | ours | Fix-up for combining !46509 and !46510 |
| 0011-0012 | ours | Keep TP-only operations and planes over 64 K pixels on the CPU |
| 0013 | BayLibre, Mesa MR !46899 | Output layout conversion |
| 0014 | ours | Let TensorFlow Lite run reshapes (fixes the SSD/MobileDet detections) |

How the A733-specific fields were found (from the vendor driver's register capture and on-board
experiments, no vendor code): [`../../docs/npu.md`](../../docs/npu.md).

Status: preview. Results match the CPU; speed on detectors is about CPU speed today
(SSD MobileNet v2 52 ms vs 45 ms on 4 CPU cores) because the graph is split around CPU
operations; that is the next work item.
