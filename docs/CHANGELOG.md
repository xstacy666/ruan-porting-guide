# Nebula OS (ruan) — Changelog

All releases are baked into the `super` image. No KernelSU / Magisk module is required
for any fix. `ruan` = POCO Pad 5G (OPD2404 / SM7435).

## v2.7 (current — `super.img`)
- **Color**: VIVID mode forced as primary (`oplus_customize_color_mode=0`,
  `display_color_mode=256`) with SurfaceFlinger saturation **1.60** applied at boot
  (re-asserted after 8 s), matching `persist.sys.sf.color_saturation=1.60`.
- **AOD fully removed** — app, feature gates, overlay bool and doze keys; no black
  flash, instant lock.
- **IR Remote removed** — app, icons, launcher shortcut, applist entry.
- **KernelSU manager removed** — it crashed without a KSU kernel; no runtime root dependency.
- **DT2W daemon stopped** — native gestures handle wake; no 1 s event spam / suspend aborts.
- **12-hour clock** forced.
- Correct LP metadata layout (v10.2, geometry @4096, 3+3 slots, virtual_ab_device).

## v2.6
- AMOLED mode with saturation 1.50 via SurfaceFlinger transaction 1022.
- First attempt at removing the crashing KernelSU manager.

## v2.5
- **Critical fix**: super metadata was written at offset 0 instead of 4096 — caused
  POCO-logo bootloop. Rebuilt with geometry at `0x1000`/`0x2000`, metadata slots at
  `0x3000+`, header v10.2 + `virtual_ab_device` (matches stock/bootable layout).
- Vivid color + saturation experiment; 12 h clock; AOD removal started.
- Flasher UI rework (boxed progress bar, Termux/Linux/Windows variants).

## v2.1
- SMS / dual-SIM IMS — virtualmodem fix in `ims.apk` / `qcrilmsgtunnel.apk` + re-signing.
- 5G data icon un-inversion (SystemUI `isDataEnabled`).
- Device Connect / Cast — signature match + SettingsProvider guard.
- Quick Unlock 4/6-digit — `oplus-services.jar` NOP + `ui_type=1` +
  `isAutoConfirmation` @0x4208f4.
- DT2W/DT2S — daemon re-arm, idc `wake=0`, legacy shell services stubbed.

## v2.0
- Appndroid Store v2.1.0.
- Blur/stroke defaults, color-mode boost, 1600x2560 display overlay, QDCM LUTs.
- Wallpaper set refresh, 120 Hz lock, DSDS second-RIL block retained.

## v1.6
- Bootloop fixes: normalized APK permissions, preserved LP metadata `attributes` field.
- DSDS second-RIL (`vendor.qcrild2`) restart.
- 5G icon un-inverted, Device Connect/Cast restored.
- 120 Hz, blur/glow, wallpaper, fast boot, AMOLED QDCM.
- Framework PerformanceManager guard.

## Data / flashing notes
- Never use `fastboot -w`. Clean install = `fastboot erase userdata` + `erase frp`
  (metadata kept). A raw metadata partition bootloops this ROM; format it in a
  recovery with `mke2fs -t ext4 -F` if needed.
- The shipped flashers ask about data wipe, flash all six partitions, and reboot.
