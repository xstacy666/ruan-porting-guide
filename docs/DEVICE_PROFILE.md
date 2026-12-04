# Device Profile — ruan / dizi

This is the device truth table. When a donor assumption conflicts with this file, the donor assumption loses.

## Identity

| Item | Value |
|---|---|
| Device | Xiaomi Redmi Pad Pro 5G / POCO Pad |
| Codenames | `ruan` (5G/cellular), `dizi` (Wi-Fi) |
| SoC | Qualcomm SM7435-AB "parrot" (Snapdragon 7s Gen 2) |
| Android base (stock line) | Android 14 / HyperOS (GKI 5.10) |
| Kernel | Linux 5.10 GKI (`android12-9` vendor baseline) or Linux 6.6.57 (reference 6.6 tree) |
| Display | 12.1" 2560x1600, 120 Hz class panel |
| Battery | 10000 mAh, 33 W |
| Characteristics | `tablet,nosdcard` (no telephony voice/SMS assumptions by default on Wi-Fi SKU) |
| Boot mode | Virtual A/B, retrofit dynamic partitions |
| Shipping API level | 31 (per reference device tree) |

## Partitioning

### Dynamic (`super`)

Logical partitions:

- `system`
- `system_ext`
- `product`
- `vendor`
- `odm`
- `vendor_dlkm`

**Filesystem:** EROFS for logical partitions. Keep EROFS unless you also change fstab, recovery expectations, and rebuild flow coherently (not recommended).

### Static / boot-critical

Typical slots/partitions you will touch:

- `boot_a/b`
- `vendor_boot_a/b`
- `dtbo_a/b`
- `vbmeta_a/b`
- `vbmeta_system_a/b`
- `super`

Do **not** casually flash `modem`, `bluetooth`, `dsp`, `abl`, `xbl`, `tz`, `userdata` metadata partitions unless you know exactly why.

## Known platform constants

From the reference `device_xiaomi_ruan-6.6` `BoardConfig.mk`:

```text
BOARD_SUPER_PARTITION_SIZE                = 9126805504
BOARD_QTI_DYNAMIC_PARTITIONS_SIZE         = 9122611200   (super - 4 MiB)
BOARD_BOOTIMAGE_PARTITION_SIZE            = 134217728
BOARD_VENDOR_BOOTIMAGE_PARTITION_SIZE     = 100663296
BOARD_DTBOIMG_PARTITION_SIZE              = 25165824
BOARD_RECOVERYIMAGE_PARTITION_SIZE        = 104857600
BOARD_BOOT_HEADER_VERSION                 = 4
BOARD_KERNEL_PAGESIZE                     = 4096
BOARD_FLASH_BLOCK_SIZE                    = 131072
TARGET_SCREEN_DENSITY                     = 320
```

`sparse super.img` on disk is smaller; raw expanded size must match the board super size.

### A/B partitions

`AB_OTA_PARTITIONS` in the reference tree:

```text
boot dtbo odm product recovery system system_ext vbmeta vbmeta_system vendor vendor_boot vendor_dlkm
```

If you change the partition set, update the A/B list, `super` group list, and
flash plan together.

## Kernel options

Two supported baselines exist. Pick one deliberately and record it.

### 5.10 (stock / caramel)

- Matches the stock vendor layer and module CRC baseline.
- `kernel_xiaomi_ruan_caramel` is Linux `5.10.269` with KernelSU + SUSFS + BBR,
  based on Xiaomi `ruan-u-oss`.
- Lowest-risk choice for a first bring-up.

### 6.6 (reference 6.6 tree)

- `kernel_xiaomi_ruan-6.6` is Linux `6.6.57`, built with `ruan_defconfig`.
- The device tree still ships **stock 5.10 vendor_dlkm modules**. Vendor init
  loads them and waits; the kernel cmdline uses:

  ```text
  module.ignore_loads=1
  ```

  so those loads succeed without loading anything. Wi-Fi starts when vendor init
  loads `qca_cld3_qca6750.ko`, so that file must stay present even though the 6.6
  kernel does not use it.
- The vendor ramdisk carries no modules in the 6.6 build.
- The dtb is built from the 6.6 kernel tree; stock board overlays come from the
  device tree's `prebuilts/dtbo.img`.
- The 6.6 tree sets `TARGET_KERNEL_VERSION := 5.10` on purpose: the vendor
  partition is the stock 5.10 userspace, so qcom-caf must build against the
  sm8450 (5.10) userspace, not sm8450-6.6.
- `RUAN_PREBUILT_KERNEL=true` uses the prebuilt `Image`/`dtb` from
  `device_xiaomi_ruan-kernel-6.6` instead of compiling.

Do not mix a 6.6 `Image` with rebuilt 5.10 modules unless you have verified the
symbol/CRC baseline. Keeping the stock modules plus `module.ignore_loads=1` is
the proven configuration.

## Boot chain notes

- Boot header version **4**, kernel image name `Image`, ramdisk LZ4.
- The device tree ships its own `prebuilts/dtbo.img`; the stock `dtbo.img` from
  the kernel-parts repo is a fallback. Do not use a donor dtbo.
- Crash logs on the 6.6 kernel go to the `rawdump` minidump partition
  (`dd if=/dev/block/by-name/rawdump` as root, then decode with
  `ruan/minidump_kmsg.py`).

## Filesystems

| Area | Expected |
|---|---|
| `system*` logical | EROFS |
| `vendor*` logical | EROFS |
| `product/system_ext/odm` logical | EROFS |
| `/data` (userdata) | F2FS with metadata encryption / wrapped key flags |

### Userdata F2FS rule

A standard `fastboot -w` may create ext4 userdata. That is a known bootloop trigger for ColorOS-style fstab expectations.

Use:

```sh
make_f2fs -f -g android \
  -O encrypt,extra_attr,project_quota,quota,casefold -C utf8 \
  /dev/block/by-name/userdata
```

## Hardware ownership (keep device-side)

These are Xiaomi/SM7435-specific and should generally remain from a known-good `ruan/dizi` base:

- `vendor/` firmware blobs and HALs
- `vendor_dlkm/` modules
- `odm/` device overlays/config where hardware-specific
- kernel `Image`/DTB/DTBO compatibility chain
- audio mixer/topology, Bluetooth/Wi-Fi firmware, display panel config
- touch/pen input firmware and nodes
- modem/radio stack (especially `ruan`)

## What a donor ROM may supply

Usually safer to take from donor:

- `system/` framework/apps/UX
- `system_ext/` framework extensions
- `product/` product apps/overlays (carefully)
- fonts/media/wallpapers/ringtones
- selected privileged apps after permission/signature audit

Never merge donor/vendor blindly into Xiaomi vendor.

## Display / refresh-rate notes

The panel supports high refresh; real active mode can still settle to 60/90 depending on:

- `settings secure oplus_customize_screen_refresh_rate`
- `peak_refresh_rate` / `min_refresh_rate`
- user preferred display mode (`cmd display ...`)
- surfaceflinger/VRR/Oplus display feature flags
- power/thermal/game mode policy

Do not claim "120 Hz fixed" unless `dumpsys display` shows active mode 120 and the UI setting sticks after reboot.

## Connectivity notes

### Wi-Fi/Bluetooth
Keep Xiaomi firmware + vendor configs. Port-side WLAN MAC `02:00:00:00:00:00` usually means firmware/modem mount or wlan service issue.

### Cellular (ruan)
5G/data/calls depend on Xiaomi vendor radio, modem, IMS/VOLTE carrier config, and APN/carrier provisioning. A donor ROM's telephony UX does not guarantee working radio.

### SMS
On this tablet port, SMS can fail even with radio in service and correct default SMS role. Framework gates (`SmsApplication`, `SmsPermissions`, IMS SMS routing, provider persistence, permission interceptors) must be validated with `logcat -b all`.

## Storage

No physical SD card characteristic by default. `/sdcard` is emulated from `/data/media/0`.

If `/sdcard` is missing:

- check `vold`/`StorageManager` state
- check `/data/media/0` SELinux label (must be `media_rw_data_file`)
- do not manually create random media dirs with wrong labels

## SELinux

Target: **enforcing**.

Porting shortcuts that break enforcing mode are technical debt. If you must debug, capture the denial and fix policy/labels; do not ship permissive as a "fix" without stating it.
