# The A733 NPU on the open stack

The Allwinner A733 has a VeriSilicon VIP9000 NanoDI+ NPU (Vivante model 0x9000, revision 0x9202,
customer 0x1000003b): 8 NN cores, 512 KB of on-chip SRAM, and no TP (tensor processor) engine.
This page records what it took to run TensorFlow Lite models on it with mainline `etnaviv` and Mesa
Teflon, and how each fact was established. No vendor code is used. Facts came from:
- the vendor driver's register-and-command capture of its own sample network;
- the vendor feature database, which Mesa already ships;
- experiments on the board.

## 1. Firmware: the SRAM belongs to the CPU after reset

SYS_CFG `0x03000008` bit 1 maps the NPU SRAM to the CPU, because the boot ROM uses it. Orange Pi's
U-Boot clears the bit; other boot paths did not, so every NPU job hung, under both the vendor driver
and etnaviv. edk2-a733 v0.6.5 clears it at boot.

## 2. Kernel: a hwdb entry

The core's feature registers read zero, so etnaviv needs a hwdb entry (`patches/0026`), and SH_EU
clock gating must be off, as on the VIPNano-SI+. Nothing else is needed: the MMU works in etnaviv's
normal mode. The NPU's power domain is off while it is idle.

## 3. Mesa: five fields that differ from the NXP i.MX8M Plus

Method:
1. Decode the vendor's NN job descriptors with Mesa's own field list: the bit layout is identical.
2. Dump Mesa's descriptor for the same kind of layer (`ETNA_MESA_DEBUG=npu_no_batching,dump_shaders`).
3. Change single words on hardware.
4. Pre-fill the output buffer with a pattern, to tell "not written" from "written zeros".

| Field | i.MX8M Plus (Mesa before) | A733 | Evidence |
|---|---|---|---|
| `in/out_image_y_stride` | image height | channel plane size (w × h), 16 bits | Vendor writes 50176 for 224×224. With the height, a 112×112×32 output touched exactly 112×112 + 31×112 bytes. |
| post-multiplier shift | 127 − exponent (+1) | biased float exponent of the scale | Vendor op 0 has 117 (≈2⁻¹⁰); all-zero output became bit-exact. BayLibre found the same on the T527 (`NN_FLOAT_POST_MULT`). |
| tile height | up to 4 rows | at most 3 rows for 1x1 kernels | With 4, some 1×1 convolutions never finish (FE, SH, NN busy); 3, 2 and 1 are all bit-exact. |
| stride 2 | TP reshuffle or first-pixel pooling | native: word 20 bit 30, full-resolution sizes, real output strides | Set on every vendor stride-2 op and no stride-1 op. A numpy reference matched the hardware's even-phase output bit for bit. |
| image offset | 4 bits | 5 bits (bit 4 in word 18 bits 29/30) | `NN_INIMAGE_OFFSET_BITS=5`; offset 0 with those bits set behaved as −16. |

Additions run as plain 1x1 convolutions over both inputs: Mesa's 1x4 reshape for V8 runs in one-pixel-wide tiles on this core (5 ms for an 80x80x16 addition).

The NPU has no TP engine, so the NHWC↔NCHW layout conversions run on the CPU. Jobs already queued
must be submitted first. TP-only operations (standalone ReLU/abs/logistic/pad) and planes over
65535 pixels stay on the CPU.

## Results (Orange Pi 4 Pro, 2026-12-02)

- MobileNetV1 quant: identical to the CPU on all 1001 outputs, 5.9 ms (CPU, 4 cores: 27 ms);
  grace_hopper → "military uniform 0.870588".
- SSD MobileNet v2 (19 ms, CPU 43 ms) and SSDLite MobileDet (17 ms, CPU 68 ms): same detections as the CPU.
- Frigate (`teflon_tfl` detector, its default MobileDet model): detects on a live camera.
- Mesa's Teflon per-layer tests (tolerance 6): 1153 of 1175 pass. 6 more cannot run on the CPU
  reference with random input. Most remaining failures are also expected failures on the i.MX8M Plus.

Next: speed (the vendor's packed 1x1 layout and taller tiles, chained jobs, the NPU's own transpose).
