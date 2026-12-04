# Donor Compatibility

Use this before touching images. The goal is to predict whether a donor ROM can become a **quiet, bootable, fixed** ruan/dizi port, or only a demo.

## Input: donor fact sheet

Fill this in `templates/port-manifest.example.yaml`.

| Field | Required | Notes |
|---|---|---|
| Donor ROM name/version | yes | exact build string |
| Donor OEM/skin | yes | e.g. AOSP-like, One UI-like, etc. |
| Donor device | yes | model/codename |
| Donor device class | yes | phone/tablet/foldable/TV |
| Donor Android version / SDK | yes | `ro.build.version.release`, `ro.build.version.sdk` |
| Donor architecture | yes | must be arm64-v8a |
| Donor partition scheme | yes | dynamic super / static |
| Donor image format | yes | raw/sparse/EROFS/ext4/erofs+super payload |
| Donor kernel version / GKI | yes | especially 5.10/5.15/6.1 |
| Donor vendor dependency | yes | low/medium/high |
| Target SKU | yes | `ruan` or `dizi` |
| Source package type | yes | payload OTA / fastboot / ROM dump / GSI |
| Available hashes | yes | SHA-256 for every input |

## Compatibility gates

Score each gate: **PASS**, **WARN**, **FAIL**.

### G1 — Architecture
- PASS: arm64-v8a (`arm64`).
- FAIL: arm32-only, x86/x86_64.

### G2 — Device class
- PASS: tablet build.
- WARN: phone build (needs tablet UI/layout/density/rotation fixes).
- FAIL: TV/auto/watch build.

### G3 — Android API / VINTF level
- PASS: donor system/framework is compatible with device vendor VINTF/manifests (same or supportable).
- WARN: minor version gap; may need manifest/compat matrix work.
- FAIL: major vendor/framework incompatibility (e.g. vendor expects old HIDL/ABI that donor removed, or donor requires HALs absent on device).

### G4 — Kernel / GKI
- PASS: donor can use device kernel+vendor_dlkm unchanged (recommended).
- WARN: donor expects different GKI generation; may boot only with device kernel and feature loss.
- FAIL: donor relies on kernel features/modules not present and cannot run on device kernel.

### G5 — Partition/layout
- PASS: donor images can be mapped into ruan super (`BOARD_SUPER_PARTITION_SIZE=9126805504`).
- WARN: donor super is larger; needs pruning/repack.
- FAIL: cannot fit required partitions after pruning.

### G6 — Filesystem
- PASS: can produce EROFS logical images.
- WARN: donor ships ext4; must convert/repack to EROFS.
- FAIL: donor depends on writable system semantics impossible under EROFS.

### G7 — Vendor dependence
- PASS: AOSP-like / low OEM HAL dependence.
- WARN: OEM features depend on proprietary services but core boot possible.
- FAIL: core boot depends on unavailable OEM TEE/crypto/framework/vendor stack.

### G8 — Boot chain
- PASS: can keep device `boot/vendor_boot/dtbo` and only port system side.
- WARN: donor boot chain needed but close enough to adapt.
- FAIL: donor requires incompatible bootloader/verified boot chain.

### G9 — SELinux / permissions
- PASS: denials are fixable with labels/policy additions.
- WARN: many OEM services need policy work.
- FAIL: core services cannot run without permissive or invasive hacks.

### G10 — Userdata / encryption
- PASS: donor expects FBE/F2FS-compatible userdata layout.
- WARN: needs fstab/prop/vold alignment.
- FAIL: unrecoverable encryption/vendor mismatch.

## Decision matrix

| Result | Action |
|---|---|
| All critical gates PASS/WARN, no FAIL | Proceed with full port attempt. |
| Any G1/G4/G5/G8 FAIL | Do not attempt full port; consider GSI-style demo only if G1/G4 pass. |
| G3/G7/G10 FAIL | Expect boot/hardware failure; stop unless you have source-level fixes. |
| Only WARNs | Proceed, but record risks and mitigation in manifest. |

Critical gates: **G1, G3, G4, G5, G8, G10**.

## Effort estimate

| Profile | Typical effort |
|---|---|
| AOSP/GSI-like, same SDK class, device kernel kept | low-medium |
| Same OEM family as device, similar Android version | medium |
| Different OEM, phone donor, heavy proprietary stack | high |
| Different OEM + major Android jump + phone-only assumptions | very high / experimental |

## Donor classes and default strategy

### AOSP / Pixel-like / GSI
- Strategy: keep device boot/vendor/odm/dtbo; flash donor system (and system_ext/product only if compatible).
- Risk: missing OEM features; expect config work.

### OEM tablet ROM (same platform class)
- Strategy: donor system/system_ext/product + device vendor/odm/kernel.
- Risk: OEM services, permissions, overlays.

### OEM phone ROM
- Strategy: donor system-side UX only; aggressively remove/disable phone-only components.
- Risk: launcher/layout, status bar, dialer/SMS assumptions, refresh rate, lockscreen, camera.

### Major Android version jump
- Strategy: only if VINTF/vendor manifests and GKI baseline are compatible; otherwise stop.
- Risk: framework/vendor ABI mismatch, selinux, encryption, dex/ART changes.

## Required output

Create `work/manifest.yaml` from template with:

- all gate scores
- selected strategy
- partitions to keep from device
- partitions to take from donor
- known risks
- go/no-go decision

Do not proceed past extraction until the manifest has a go/no-go.
