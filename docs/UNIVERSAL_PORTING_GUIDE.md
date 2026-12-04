# Universal Cross-ROM Porting Guide — `ruan` / `dizi`

Goal: port a donor OEM Android ROM to Xiaomi Redmi Pad Pro 5G (`ruan`) or POCO Pad / Redmi Pad Pro Wi-Fi (`dizi`) while keeping the SM7435 hardware layer working.

This guide is **donor-agnostic**. It applies to ColorOS/OxygenOS, HyperOS/MIUI, One UI, Pixel/AOSP/GSI, Nothing OS, or any other Android derivative — provided the ROM passes the compatibility gates.

---

## 0. Principles

### 0.1 Device layer wins

`ruan`/`dizi` has Qualcomm SM7435 hardware with a GKI 5.10 vendor layer. The donor's framework/apps may boot, but the device's physical hardware is driven by Xiaomi/Qualcomm vendor blobs, firmware, DTBO, and kernel modules.

Default rule:

```text
Donor: system framework, UX, apps, themes, language/assets, some overlays
Device: kernel, vendor, vendor_dlkm, odm hardware config, dtbo, firmware, fstab, RIL/modem, panel/touch config
```

Only deviate with evidence.

### 0.2 No blind full-ROM flash

A donor `super.img` built for another board will not magically respect `ruan` fstab, VINTF, SELinux, HAL manifests, or kernel symbol CRCs. Rebuild images deliberately.

### 0.3 Minimize the delta

Start from a known-good `ruan`/`dizi` baseline. Change the smallest set of partitions needed for the donor UX. Add one subsystem at a time.

### 0.4 Evidence over assumptions

Every claim must have evidence:

- `getprop`
- `dumpsys activity services`
- `dumpsys display`
- `dumpsys media.audio_policy`
- `dumpsys telephony.registry`
- `logcat -b all`
- `dmesg` / ramoops / recovery logs
- actual user action (tap, call, SMS, Wi-Fi toggle)

---

## 1. Define the port target

Before extracting anything, write a one-page target spec:

| Field | Example |
|---|---|
| Donor ROM family | OEM skin name and version |
| Donor device class | phone / tablet / foldable |
| Donor Android version | Android 14/15/16/17 etc. |
| Donor architecture | arm64 required for this device |
| Donor partition style | dynamic super / static |
| Donor kernel ABI | GKI 5.10 compatible? |
| Donor vendor dependency level | high (OEM HALs) / low (AOSP-like) |
| Device SKU target | `ruan` (cellular) or `dizi` (Wi-Fi) |
| Goal | full daily driver / UI demo / GSI-style bring-up |

Define non-goals too: NFC, stylus hover,VoLTE, banking apps, etc.

---

## 2. Compatibility gates

Do these before serious work. Details in [`DONOR_COMPATIBILITY.md`](DONOR_COMPATIBILITY.md).

| Gate | Pass condition |
|---|---|
| Architecture | arm64 images only |
| Android version | Donor SDK close enough to framework/vendor compatibility matrix |
| Kernel GKI | Donor vendor modules compatible with GKI 5.10 or can be excluded |
| Dynamic partition map | Can be mapped into `ruan` super layout |
| Filesystem | Can keep EROFS logical images |
| Boot chain | Can build valid `boot`/`vendor_boot`/`dtbo`/vbmeta for device |
| VINTF | Device vendor manifests satisfy framework requirements |
| SELinux | Policy can be extended; no need to ship permissive |
| Hardware dependence | Donor does not require irreplaceable OEM hardware services |
| Recovery/flashing | Known good OrangeFox/fastbootd path exists |

**Fail rule:** If more than two critical gates fail, expect a demo-at-best port, not a daily driver.

---

## 3. Build a clean workspace

Recommended layout (generic names, no personal paths):

```text
work/
  donor/                 # extracted donor images
  target/                # known-good ruan/dizi baseline
  trees/
    system/
    system_ext/
    product/
    vendor/              # normally keep device vendor
    odm/                 # normally keep device odm
    my_product/          # OEM-specific product partition, if any
  out/
  logs/
  manifest.yaml
```

Rules:

- Do not store secrets, tokens, personal IDs, or private logs in the repo.
- Keep donor blobs out of git; track only notes/scripts.
- Hash every input image and output image.
- Use a manifest so each attempt can be reproduced. See [`templates/port-manifest.example.yaml`](../templates/port-manifest.example.yaml).

---

## 4. Capture the baseline

### 4.1 Baseline images from a known-good ROM

Keep a copy of:

```text
boot.img
vendor_boot.img
dtbo.img
vbmeta.img
vbmeta_system.img
super.img
```

Also record:

```sh
fastboot getvar all
adb shell getprop
adb shell dumpsys partition
adb shell dmctl list devices
adb shell lpdump /dev/block/by-name/super   # if available
```

### 4.2 Capture device facts

From the running known-good system:

```sh
adb shell getprop | grep -E 'ro.product|ro.build|oplus|xiaomi|qcom|vendor'
adb shell dumpsys surfaceflinger
adb shell dumpsys display
adb shell dumpsys media.audio_policy
adb shell dumpsys wifi
adb shell dumpsys telephony.registry
adb shell dumpsys package | grep -E 'overlay|launcher|systemui'
adb shell pm list packages -s > logs/packages-system.txt
adb shell pm list packages -3 > logs/packages-thirdparty.txt
```

Save:

- `build.prop` files
- `fstab.qcom` / `fstab.*`
- `vendor/etc/vintf/`
- `system/etc/vintf/`
- `config.fs`
- `init*.rc`
- SELinux file contexts and `.te` policy summaries
- `dtbo.img`
- `vendor/lib64/modules` list / `modules.load`

### 4.3 Identify the real hardware SKU

```sh
adb shell getprop ro.product.device
adb shell getprop ro.product.model
adb shell getprop ro.product.name
adb shell getprop ro.boot.hwc
adb shell getprop ro.boot.hwname
adb shell getprop ro.boot.product.hardware.sku
```

Record whether the target is cellular (`ruan`) or Wi-Fi (`dizi`) so telephony overlays can be included/excluded correctly.

---

## 5. Extract the donor ROM

Donor formats vary. Common cases:

### 5.1 OTA zip with `payload.bin`

```sh
payload-dumper-go -o donor/ payload.bin
```

You will usually get:

```text
system.img
system_ext.img
product.img
vendor.img
odm.img
vendor_dlkm.img
boot.img
vendor_boot.img
dtbo.img
vbmeta*.img
```

### 5.2 Full fastboot ROM

Look for `super.img`, `boot.img`, `vendor_boot.img`, `dtbo.img`, `vbmeta*.img`.

### 5.3 Sparse images

Check for sparse header `0xed26ff3a`:

```sh
file super.img
simg2img super.img super.raw.img
```

Verify size:

```sh
stat -c '%s' super.raw.img
lpdump super.raw.img
```

For `ruan`, raw super size must match the device layout (see `DEVICE_PROFILE.md`).

### 5.4 EROFS trees

Mount or extract with tools supporting EROFS (`erofs-utils`):

```sh
fsck.erofs -l system.img
mkdir -p trees/system
mount -t erofs -o loop,ro system.img trees/system   # if permitted
```

When rebuilding, do not lose xattrs/SELinux labels. Use the ROM's `file_contexts`.

---

## 6. Decide the port strategy

| Strategy | What you keep | What you replace | Risk | Use when |
|---|---|---|---|---|
| **System-only OEM UX** | device vendor/odm/kernel/dtbo | donor `system`, `system_ext`, some `product` | medium | most practical OEM-to-ruan ports |
| **GSI-style** | device vendor/odm/kernel/boot | generic system image | medium/high | AOSP-like donor or experimental |
| **Full donor image set** | only bootloader/modem | most dynamic partitions + boot chain | high | rare; same platform/firmware family |
| **Overlay/module layer** | whole known-good ROM | overlays/properties/scripts | low | visual/behavior tweaks, not full port |

For `ruan/dizi`, the recommended first attempt is **system-only OEM UX**: donor system-side UI, device hardware layer unchanged.

---

## 7. Rebuild the vendor/system relationship

### 7.1 VINTF compatibility

Compare:

```text
donor system/etc/vintf/manifest.xml
device vendor/etc/vintf/manifest.xml
device vendor/etc/vintf/compatibility_matrix.xml
```

Use `vintf_object` checks where available. Missing required HALs will cause boot loops, service crashes, or missing hardware.

Common fixes:

- remove donor framework requirements that the device vendor cannot satisfy
- add compatible device-side manifest entries only if real HALs exist
- don't fake hardware support in VINTF to "make it boot"

### 7.2 Proprietary HALs

If the donor system depends on an OEM HAL absent on ruan:

- locate the equivalent AOSP interface
- patch/stub only at framework level with a documented fallback
- avoid shipping fake vendor services that can mask real failures

### 7.3 Firmware mounts

Do not break:

- `/vendor/firmware_mnt` (Wi-Fi/modem firmware)
- `/vendor/bt_firmware`
- DSP/camera/audio firmware paths referenced by vendor `.rc` files

A wrong mount often presents as "hardware missing" rather than a clear error.

---

## 8. Kernel, boot, DTBO

### 8.1 Keep kernel and vendor modules consistent

On SM7435, display and other vendor modules are built against specific kernel symbol CRCs. Mixing kernels/modules can produce:

- black screen / splash stuck
- touch dead
- `msm_drm` failures
- camera / audio HAL failure

Use either:

- stock-compatible GKI `Image` and matching vendor modules, or
- rebuilt kernel using the same symbol baseline as the vendor modules.

Two proven options exist for `ruan` (see [`SOURCES.md`](SOURCES.md)):

1. **5.10 baseline** — stock kernel or the caramel kernel (`5.10.269`), with the
   matching stock `vendor_dlkm` modules. Lowest risk.
2. **6.6 baseline** — `kernel_xiaomi_ruan-6.6` (`6.6.57`) with **stock 5.10
   `vendor_dlkm` modules kept in place** and `module.ignore_loads=1` on the
   kernel cmdline. Vendor init still loads them; the kernel makes the loads
   succeed without loading anything. The vendor ramdisk carries no modules.
   Wi-Fi depends on `qca_cld3_qca6750.ko` being present for vendor init to reach
   its start point, even though the 6.6 kernel does not use it.

If you use the 6.6 tree, also keep `TARGET_KERNEL_VERSION := 5.10` for the
userspace build (stock vendor is 5.10 userspace) and let the kernel source
provide `Image` and `dtb/ruan.dtb`.

### 8.2 boot / vendor_boot

Do not mix donor boot with ruan vendor_boot unless you know the ramdisk/GKI requirements.

For this device, preserve:

- boot header version **4**, kernel image name `Image`, LZ4 ramdisk
- kernel cmdline required for fstab/dm-verity/slot (including
  `module.ignore_loads=1` on the 6.6 configuration)
- vendor_boot ramdisk modules and firmware loaders (none for the 6.6 kernel)
- `BOARD_INCLUDE_DTB_IN_BOOTIMG` behavior from the reference tree

### 8.3 DTBO

Keep device DTBO unless donor is from the same board/platform. Donor DTBO can disable panel/touch/camera nodes or declare nonexistent hardware.

The reference 6.6 device tree ships its own `prebuilts/dtbo.img` because a dizi
ROM's ruan entry lacked camera nodes. Use the ruan dtbo, not a dizi or donor one.

### 8.4 Crash logs on 6.6

The 6.6 kernel saves its log in the `rawdump` minidump. Read it as root:

```sh
dd if=/dev/block/by-name/rawdump of=/tmp/rawdump.bin
```

Then decode with `ruan/minidump_kmsg.py` from the kernel tree. This is often the
only evidence available when the device resets before adb starts.

---

## 9. Properties, overlays, and UI

### 9.1 Identity and SKU

Decide deliberately:

- `ro.product.model`, `ro.product.name`, `ro.product.brand`, `ro.product.manufacturer`
- `ro.product.device`, `ro.build.fingerprint`, `ro.build.display.id`
- `ro.build.version.release`, `ro.build.version.sdk`
- `ro.build.characteristics` (tablet/nosdcard)
- SKU props controlling cellular/Wi-Fi variants

Changing identity can unlock OEM UI paths but can also break Play certification, carrier apps, feature gating, and OTA checks. Record what you change and why.

### 9.2 RRO/static overlays

Common overlay targets:

- launcher grid metrics (tablet vs phone layout)
- rounded corners
- density / font scale
- status bar / navigation layout
- color resources
- default refresh rate settings
- feature flags (Breeno/assistant/AI cards, etc.)

Install overlays into the correct partition path (`/system/overlay`, `/system_ext/overlay`, `/product/overlay`, `/vendor/overlay`, or OEM-specific equivalents) and enable RROs with:

```sh
cmd overlay list
cmd overlay enable --user 0 <overlay.package>
```

### 9.3 Permission/ownership

Before image creation:

```text
directories: 0755, owner 0:0
normal files: 0644, owner 0:0
executables: 0755, owner 0:0
```

Bad permissions can produce boot-looping SystemServer `SecurityException` or silent service failure.

---

## 10. SELinux

Target: enforcing.

- Keep donor `file_contexts` consistent with where files are installed.
- Use `restorecon -R` on staged trees where possible.
- Fix denials with policy rules or labels, not by shipping permissive.
- Avoid manual creation of `/data/media/*`; let `vold` own it. If seeding is unavoidable, label it `media_rw_data_file`.

Debug denials:

```sh
adb shell logcat -b all | grep -i 'avc'
adb shell dmesg | grep -i 'avc'
```

---

## 11. Packaging dynamic partitions

### 11.1 Filesystem

Rebuild logical images as EROFS with compression, e.g.:

```sh
mkfs.erofs -zlz4hc,9 -C4096 --all-root \
  --mount-point=system --file-contexts=file_contexts \
  system.img trees/system
```

Use the correct `--mount-point` for each image.

### 11.2 `super.img`

Use `lpmake` with the device's exact layout and super size:

- block size 4096
- dynamic partition list and sizes from the target device
- correct slot suffixes when making slot-specific images

Do not hand-assemble LpMetadata extents. If you parse/patch metadata, preserve the 4-byte `attributes` field; dropping it shifts extents and can map `system_a` onto another partition.

Verify after packing:

```sh
lpdump super.img
simg2img super.img super.raw.img
stat -c '%s' super.raw.img
```

Raw expanded size must match the device super size from `DEVICE_PROFILE.md`.

---

## 12. Flashing safely

Read [`FLASHING_AND_RECOVERY.md`](FLASHING_AND_RECOVERY.md) in full before a risky flash.

Summary:

- Know current mode: bootloader fastboot vs fastbootd.
- Do not use `fastboot -w`.
- Flash boot chain and super consistently for both slots as appropriate.
- Flash vbmeta/vbmeta_system with verification disabled only when required by your image set and document it.
- Use direct USB where possible; USB hubs can break Xiaomi ABL fastboot transfers.
- Use fastbootd fallback for `super` if bootloader fastboot refuses it.
- Keep `flash_log.txt` / `getvar all` output for failures.

---

## 13. First boot

### 13.1 Watch the boot

```sh
adb logcat -b all -v threadtime
adb wait-for-device shell 'while [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 1; done'
```

If no adb:

- use recovery logs
- check `ramoops`/pstore
- check kernel `dmesg` via recovery or serial if available

### 13.2 Triage order

1. Does bootloader hand off to kernel?
2. Does init mount system/vendor via dynamic partitions?
3. Does `vold` mount `/data`?
4. Does zygote/SystemServer start?
5. Does SystemUI start?
6. Does launcher render?
7. Do hardware services start (surfaceflinger, audio, wifi, telephony, camera)?

Do not debug Wi-Fi if `/data` is not mounted.

---

## 14. Subsystem bring-up order

Bring up in dependency order:

1. **Storage** — `/data`, `/sdcard`, FUSE, media scanner
2. **Display** — panel, density, refresh rate,rotation, corners
3. **Input** — touch, pen, gestures, DT2W/DT2S
4. **System UI/launcher** — overlays, navigation, status bar, lockscreen/PIN
5. **Network** — Wi-Fi, Bluetooth, hotspot
6. **Audio** — speakers, mic, voice call, media, Bluetooth audio
7. **Camera** — HAL, torch, focus, both cameras
8. **Cellular (`ruan`)** — SIM, data, calls, SMS, IMS/VoLTE/VoWiFi
9. **Sensors/charging** — orientation, proximity, battery, fast charge
10. **OEM features** — assistant, AI widgets, cross-device, themes

Validate each with an actual device action, not just process existence.

---

## 15. Cross-OEM adaptation notes

Every OEM ROM has its own quirks. Use this table to choose what to extract and what to expect.

| Donor family | Usually portable | Usually device-owned / problematic |
|---|---|---|
| ColorOS / OxygenOS (OPPO/OnePlus) | framework/apps/themes/overlays, OPlus UX services | OPlus HALs, crypto/TEE, keyguard/SystemUI patches, permission interceptors, launcher tablet metrics |
| HyperOS / MIUI (Xiaomi) | MIUI/HyperOS UX, some apps, themes | Xiaomi vendor already partly compatible, but version/keyguard/ MiService/cloud dependencies may conflict |
| One UI (Samsung) | apps, theme resources, some framework resources | Samsung HALs, Knox, Secure Folder, Samsung push/services, bootloader/vendor assumptions |
| Pixel / AOSP / typical GSI | system framework and apps, clean permissions model | Google-certified services assumptions, Pixel HALs, Verified Boot, adaptive HVAC/carrier configs |
| Nothing OS / other Android skins | launcher/UX/apps | vendor-specific gestures, HALs, notification services |

General cross-OEM mapping:

```text
OEM "system/product" UX  -> candidate for port
OEM "vendor"             -> almost never transplant directly
OEM "boot/dtbo"          -> keep device version unless same board
OEM "fstab/init"         -> compare, keep device defaults
OEM "SELinux"            -> port rules only where the matching service is ported
```

### Common OEM-specific traps

- **Assistant/AI cards**: depend on proprietary cloud and widget provider APKs; if absent, disable the config rather than leaving dead entries.
- **Privacy/password**: OEM TEE HAL may be missing; patch framework checks or provide a documented shim, do not pretend hardware exists.
- **Permission interceptors**: OEM security apps can silently deny SMS/calls/overlay actions; audit `logcat` for caller rejection messages.
- **Keyguard/PIN length**: OEM SystemUI may hardcode phone behavior; validate 4/6-digit and alphanumeric PIN paths.
- **Launcher grid**: phone-derived metrics cause overlapping cards; ship tablet overlay and recompute layout.
- **Refresh rate**: OEM VRR/OTI policies may lock 60/90 Hz after screen-off; verify after sleep/wake.
- **Calls/SMS**: separate subsystems; in-service radio does not mean SMS or calls work.

---

## 16. Debugging playbook

See [`DEBUGGING_PLAYBOOK.md`](DEBUGGING_PLAYBOOK.md). Start with symptom, then collect targeted evidence.

High-value commands:

```sh
adb logcat -b all -v threadtime > logs/boot.log
adb shell dmesg > logs/dmesg.txt
adb shell getprop > logs/getprop.txt
adb shell dumpsys activity services > logs/services.txt
adb shell dumpsys package > logs/packages.txt
adb shell cmd package list packages -f -s
adb shell cmd overlay list
adb shell settings list global
adb shell settings list secure
adb shell settings list system
```

---

## 17. Validation

Before calling a port usable:

- [ ] Boots twice from cold
- [ ] `/data` and `/sdcard` mount correctly
- [ ] No bootloop on first setup
- [ ] Wi-Fi toggle and reconnect after reboot
- [ ] Bluetooth pair + audio
- [ ] Speaker/mic in call and media
- [ ] Both cameras + torch
- [ ] SIM detected, data works (`ruan`)
- [ ] Outgoing call and incoming call (`ruan`)
- [ ] Outgoing and incoming SMS (`ruan`)
- [ ] Screen off/on + refresh rate stays intended
- [ ] Touch/pen after suspend
- [ ] SELinux enforcing
- [ ] Known bugs documented
- [ ] No private data/secrets in repo/logs

---

## 18. Anti-patterns

Do not:

- flash a donor `vendor` because the UI "looks right"
- use `fastboot -w` to fix everything
- disable SELinux permanently as a fix
- fake VINTF HALs with no implementation
- patch calls/SMS by granting app permissions alone
- claim a feature works because an APK is installed
- leave local absolute paths, device serials, tokens, or personal logs in the repo
- ship an image set you cannot reconstruct from documented steps

---

## 19. Deliverables for a port attempt

Each attempt should produce:

```text
manifest.yaml
logs/flash_log.txt
logs/first_boot.log
logs/getprop.txt
logs/dumpsys-*.txt
out/*.img (not committed)
SHA256SUMS
notes.md (what changed and why)
known-bugs.md
```

No proprietary firmware dumps; no private identifiers; no secrets.

---

## 20. Final mindset

A port is a system, not a zip. Every layer must agree:

```text
bootloader -> boot/vendor_boot/dtbo -> kernel/modules -> vendor/firmware
    -> dynamic partitions -> framework -> apps -> settings -> user action
```

Fix the lowest broken layer first.
