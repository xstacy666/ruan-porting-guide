# Reference Sources (noble6 ruan projects)

These are the **known-good reference implementations** for `ruan`. Use them to
check your assumptions, borrow configuration, and compare boot chains. They are
not a substitute for the compatibility gates — a donor ROM still has to pass
`DONOR_COMPATIBILITY.md`.

> All links below are third-party open-source projects. Verify license and
> current branch state before using code. Do not copy proprietary blobs unless
> their license allows redistribution.

## 1. Kernel 6.6 device tree

| | |
|---|---|
| Repo | https://github.com/noble6/device_xiaomi_ruan-6.6 |
| Branch | `axion` |
| Purpose | Full device tree for `ruan` running the Linux 6.6 kernel |
| Target ROM | AxionOS (LineageOS 23.2 based), also tested with crDroid 17 |
| Vendors | Blobs from HyperOS `OS3.0.303.0.WFSMIXM` (Global) |

What to take from it:

- `BoardConfig.mk`: partition sizes, EROFS types, boot header v4, cmdline.
- `device.mk` / `lineage_ruan.mk`: package set, tablet characteristics, HAL list.
- `configs/audio/`: audio policy, mixer paths, backend/card definitions.
- `configs/hidl/`: VINTF manifest and framework matrix for ruan.
- `pen/`: Redmi/POCO Smart Pen pressure support.
- `patches/`: patches for `build/make`, `frameworks/base`, `frameworks/native`,
  `vendor/lineage`.
- `manifest/ruan.xml`: the exact project set used to build.

Known state from the project README (AxionOS 2.9 / crDroid 17):

- Working: display 120/60 Hz with sleep/wake, night light, GPU, video, touch and
  pen, speakers, Wi-Fi, Bluetooth, sensors, cameras, mobile data on 5G, calls,
  SMS, IMS, battery/charging, thermals, USB (adb/MTP), SELinux enforcing.
- Not working: DisplayPort over USB-C.
- Known cosmetic issue: short grey screen at the Mi logo during boot.

This is the strongest available evidence that **SMS/calls/IMS work on ruan**
when the framework and telephony stack are compatible. If a donor port has SMS
failing while radio is in service, compare against this tree's telephony
configuration rather than assuming the hardware is the problem.

## 2. Kernel source (6.6)

| | |
|---|---|
| Repo | https://github.com/noble6/kernel_xiaomi_ruan-6.6 |
| Branch | `axion` |
| Version | Linux 6.6.57 |
| Purpose | Kernel source built with `ruan_defconfig` |

Build notes from the device tree:

- Built from source with the default kernel clang.
- The dtb is built from the same tree (`arch/arm64/boot/dts/ruan/ruan.dtb`).
- Stock board overlays come from `prebuilts/dtbo.img`.
- After a crash, the 6.6 kernel stores its log in the `rawdump` minidump.

## 3. Prebuilt kernel parts (6.6)

| | |
|---|---|
| Repo | https://github.com/noble6/device_xiaomi_ruan-kernel-6.6 |
| Branch | `axion` |
| Purpose | Prebuilt `Image`, `dtb/ruan.dtb`, `dtbo.img`, stock vendor modules |

Used at `device/xiaomi/ruan-kernel`. Set `RUAN_PREBUILT_KERNEL=true` in the
device tree to boot the prebuilt `Image`/`dtb` instead of compiling.

Critical detail: the directory `modules/vendor_dlkm/` contains **stock 5.10
vendor modules**, even in the 6.6 build. The 6.6 kernel does not use them, but
vendor init still loads them and waits. The kernel cmdline sets:

```text
module.ignore_loads=1
```

so those loads succeed without loading anything. Wi-Fi also starts when vendor
init loads `qca_cld3_qca6750.ko`, so that file must exist even though the 6.6
kernel does not use it. The vendor ramdisk carries no modules.

This is the single most important integration trick in the 6.6 tree. A 6.6
kernel port that drops `vendor_dlkm` or `module.ignore_loads=1` will lose Wi-Fi
or hang in vendor init.

## 4. Vendor blobs (6.6 builds)

| | |
|---|---|
| Repo | https://github.com/noble6/vendor_xiaomi_ruan-6.6 |
| Branch | `axion` |
| Purpose | Vendor blobs matching the 6.6 device tree |
| Source | HyperOS `OS3.0.303.0.WFSMIXM` (Global) |

Use this when building a 6.6-based ROM. It is **not** a drop-in replacement for
a donor's vendor partition in a cross-ROM port; it is the device vendor layer
for an AOSP/Lineage-style build.

## 5. Toffee kernel (6.6 + KernelSU Next + SUSFS)

| | |
|---|---|
| Repo | https://github.com/noble6/toffee_kernel_xiaomi_ruan |
| Branch | `main` |
| Version | Linux 6.6.57 |
| Extra | KernelSU Next + SUSFS |

Use only when the target ROM is meant to ship root. For a public/stable port,
prefer the plain 6.6 kernel and bake fixes into the ROM. Root-only fixes do not
count toward "fixed" in this guide.

## 6. Caramel kernel (5.10 + KernelSU + SUSFS + BBR)

| | |
|---|---|
| Repo | https://github.com/noble6/kernel_xiaomi_ruan_caramel |
| Branches | `caramel`, `caramel-ksun` |
| Version | Linux 5.10.269 |
| Extra | KernelSU + SUSFS + BBR, based on Xiaomi `ruan-u-oss` |

This matches the stock 5.10 vendor layer. Use it when staying on a 5.10-based
ROM and you need the matching module/CRC baseline. It is the lower-risk kernel
choice for a first bring-up.

## 7. Strand (performance + blur engine)

| | |
|---|---|
| Repo | https://github.com/noble6/strand |
| Branch | `main` |
| License | Apache-2.0 (Resona audio parts GPL-3.0-or-later) |

Strand is a performance/smoothness layer, not a boot dependency. It provides:

- `strandd` (root daemon, own SELinux domain) + `strandctl`
- an updatable APEX `org.strand.core`
- a system app for profiles / per-app profiles / health
- a SurfaceFlinger blur optimization patch
- Resona audio effect (optional)

Integration requirements (from its README):

```make
STRAND_DEVICE_CONFIG := $(LOCAL_PATH)/configs/strand/device.conf
$(call inherit-product-if-exists, vendor/strand/strand.mk)
```

- Apply `patches/frameworks/native/*` for the blur filter.
- Device SELinux policy must grant `strandd` access to the vendor sysfs it reads.
- The device needs a system_ext compat ignore file that declares `new_objects`.
- APEX keys are generated once per ROM tree and must be backed up; updates must
  carry the same keys.
- Without the policy/keys/compat work, Strand will fail to start or fail to
  update. Treat it as an optional post-boot enhancement, never as part of
  first-boot bring-up.

## How to use these sources

1. **If the donor is LineageOS/Axion/crDroid-like (AOSP base)** — start from
   `device_xiaomi_ruan-6.6` + `vendor_xiaomi_ruan-6.6` + one of the kernels.
   This is the best-supported path.
2. **If the donor is a stock OEM ROM** — keep this device tree as the reference
   for partition layout, VINTF, audio config, and telephony; port the donor
   system side per `UNIVERSAL_PORTING_GUIDE.md`.
3. **If SMS/calls fail on an OEM port** — diff the telephony-related config
   (APN, carrier config, IMS, `SmsApplication`/`SmsPermissions` behavior) against
   a build from this device tree, which is documented as SMS/IMS-working.
4. **If you need root features** — use Toffee/Caramel only for your own builds.
   Do not make a released port depend on KernelSU.
5. **If the port boots but feels janky** — consider Strand after the validation
   matrix passes, not before.

## Version pinning

Record the exact commit you used for each repo in `work/manifest.yaml`:

```yaml
reference_sources:
  device_tree: "https://github.com/noble6/device_xiaomi_ruan-6.6@<commit>"
  kernel: "https://github.com/noble6/kernel_xiaomi_ruan-6.6@<commit>"
  kernel_prebuilt: "https://github.com/noble6/device_xiaomi_ruan-kernel-6.6@<commit>"
  vendor: "https://github.com/noble6/vendor_xiaomi_ruan-6.6@<commit>"
```

Branches move. A build is only reproducible when the commit is recorded.
