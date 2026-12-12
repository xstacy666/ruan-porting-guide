# Known Fixes (ruan/dizi bring-up)

Sanitized lessons from real porting work. No personal data, device serials, tokens, or private logs.

## Boot / packaging

### Bootloop at logo (PS_HOLD / SystemServer crash)
**Symptoms:** POCO logo then reboot/shutdown; `Reset Trigger: PS_HOLD` in PMIC log.
**Causes found:**
- Staged APK/jar files had wrong mode (`0600/0660`). `PackageManagerService` / SystemServer failed with permission denial.
- LpMetadata repack bug: missing 4-byte `attributes` field shifted extents, mapping `system_a` over wrong extent.
**Fix:**
- Normalize ownership/permissions before packing (`0755` dirs, `0644` files, `0755` executables, owner `0:0`).
- Rebuild `super.img` with correct `lpmake` layout; never hand-pack extents without preserving the attributes field.

### LpMetadata extent shift (critical)
When parsing/patching `LpMetadataPartition`, preserve:
```python
attrs, first_extent_index, num_extents, group_index = struct.unpack('<IIII', pdata[36:52])
```
Omitting `attributes` shifts all following fields by 4 bytes.

### Super metadata written at offset 0 (bootloop at logo)
**Symptom:** super flashes fine but the device loops at the logo. `lpdump` on the host looks correct.
**Cause:** the host `lpmake` wrote the metadata area starting at offset 0:
`gDla` geometry at `0x0`, `0PLA` metadata at `0x1000`.
The bootloader/init reads the geometry at `0x1000`, so it finds nothing.
**Correct layout (stock and bootable images):**
- `0x0000` reserved page (4096 zero bytes)
- `0x1000` primary `LpMetadataGeometry`
- `0x2000` backup `LpMetadataGeometry`
- `0x3000` first metadata slot (`metadata_max_size` each; 3 primary + 3 backup for slot count 3)

**Verify before flashing:**
```sh
simg2img super.img super.raw
python3 - super.raw <<'PY'
import sys
d=open(sys.argv[1],'rb').read(65536)
print([hex(i) for i in range(65536) if d.startswith(b'gDla',i)])
print([hex(i) for i in range(65536) if d.startswith(b'0PLA',i)])
PY
# expect gDla at 0x1000,0x2000 and 0PLA at 0x3000,0x13000,...
```
**Fix:** re-place the metadata at those offsets after `lpmake` (copy the geometry and each metadata slot), or use a liblp whose `LP_PARTITION_RESERVED_BYTES` matches the device. Also keep `--virtual-ab` when the stock image carries the `virtual_ab_device` header flag.

Do not trust a local `lpdump` alone: if the local liblp uses the same wrong offset as `lpmake`, the check passes while the device still cannot boot.

### 6.6 kernel with stock 5.10 vendor modules
**Symptom if done wrong:** black screen, Wi-Fi missing, or vendor init hangs waiting for modules.
**Cause:** the 6.6 kernel does not use the stock 5.10 `vendor_dlkm` modules, but vendor init still loads them and waits. Wi-Fi also starts only when vendor init reaches the `qca_cld3_qca6750.ko` load.
**Fix (proven in the reference 6.6 tree):**
- keep the stock 5.10 `vendor_dlkm` modules in the image;
- add `module.ignore_loads=1` to the kernel cmdline so the loads succeed without loading;
- keep the vendor ramdisk free of modules for the 6.6 kernel;
- build userspace with `TARGET_KERNEL_VERSION := 5.10` (stock vendor is 5.10 userspace);
- use the ruan `prebuilts/dtbo.img`.

### Grey screen at Mi logo (6.6 reference)
**Symptom:** short grey flash at the Mi logo during boot.
**Status:** known cosmetic issue in the reference 6.6 tree, boot continues.
**Fix:** none required for function; do not treat as a boot failure until you
confirm boot actually stops.

### OrangeFox "Unable to unmap dynamic partitions"
**Cause:** recovery mapper created duplicate slot suffix mappings; unmap failed.
**Fix:** do not depend on recovery unmap for formatting. Use direct `make_f2fs` on userdata block from a trusted root shell/recovery environment.

**ruan notes:** the error only affects OrangeFox's own mount/wipe menu. Flashing and booting are unaffected because the kernel reads the super metadata directly. From the OFox terminal:

```sh
mke2fs -t ext4 -F /dev/block/bootdevice/by-name/metadata
make_f2fs -f /dev/block/bootdevice/by-name/userdata
```

In fastbootd, `fastboot -w` can also fail with `Partition doesn't exist` when that fastbootd build does not expose `userdata`. Erase/format from bootloader fastboot or recovery instead.

## Data / storage

### Bootloop after userdata format
**Cause:** `fastboot -w` created ext4 userdata; ROM expects F2FS + metadata encryption flags.
**Fix:** never use `fastboot -w`. Format with:
```sh
make_f2fs -f -g android -O encrypt,extra_attr,project_quota,quota,casefold -C utf8 /dev/block/by-name/userdata
```

**Metadata must be formatted too.** Erasing `metadata` (e.g. `fastboot erase metadata`) leaves it raw; early init mounts `/metadata` as ext4 and the boot loops at the logo. dmesg in recovery shows:
```
EXT4-fs (sda9): VFS: Can't find ext4 filesystem
F2FS-fs (sda21): Magic Mismatch, valid(0xf2f52010) - read(0x0)
```
Format both before booting:
```sh
mke2fs -t ext4 -F /dev/block/bootdevice/by-name/metadata
make_f2fs -f /dev/block/bootdevice/by-name/userdata
```

### `/sdcard` missing (boot completes)
**Cause:** `/data/media/0` had wrong SELinux label (`unlabeled`), so vold/media provider could not create storage.
**Fix:** diagnose first; do not wipe data. Correct media dir ownership/label and let vold recreate:
- ensure `/data/media` is mode `0770`
- remove bad `/data/media/0` only if needed
- `restorecon -R /data/media`
- confirm label becomes `u:object_r:media_rw_data_file:s0`

## Flashing

### `fastboot flash super` fails / hangs
**Symptoms:** device listed but flash hangs, or bootloader fastboot refuses super.
**Causes:**
- Xiaomi ABL fastboot unreliable with USB hubs / some host controllers.
- Super flashing may need userspace fastbootd.
**Fix:**
- prefer direct USB connection.
- try bootloader fastboot for boot chain; if super fails, `fastboot reboot fastboot` and flash super in fastbootd.
- keep `flash_log.txt` and `fastboot getvar all`.

### AVB / vbmeta
Modified images may require vbmeta verification disabled per package instructions. If fastboot reports `Failed to find AVB_MAGIC` when using disable flags, use the package's plain vbmeta images as provided and document the exact fastboot behavior.

## Display / UI

### 120 Hz drops / touch-idle pause
**Symptoms:** stutter, 60/90 Hz lock, refresh drops after screen off.
**Causes observed in OPlus stack:** VRR/OTI keyguard pause behavior; wrong refresh props/settings.
**Fix pattern:**
- verify active mode with `dumpsys display`
- set device-proven refresh props/settings
- test after reboot and after screen-off/on
- only claim fixed with active mode evidence

### Launcher home screen overlap
**Cause:** tablet launcher metrics overlay removed/missing; launcher used phone-like cached layout.
**Fix:**
- keep the tablet launcher resource overlay in the ROM
- enable overlay for user 0
- clear launcher layout cache keys if needed
- restart launcher
- verify grid/cell sizes

### AOD black flash and lock delay
**Symptom:** after locking, a black screen flashes for a moment before the display turns off (~1.7 s total).
**Cause:** `doze_always_on=1` starts doze/AOD while the Oplus AOD switch (`Setting_AodEnable`) is 0, so SystemUI shows a black AOD layout and tears it down immediately.
**Fix:** keep the settings consistent. Without AOD:
```sh
settings put secure doze_always_on 0
settings put secure Setting_AodEnable 0
settings put secure Setting_AodSwitchEnable 0
```
Locking then goes straight `BRIGHT -> OFF` (~100-160 ms; verify in logcat `DisplayPowerController ... policy:BRIGHT->OFF`). With AOD wanted, enable both Oplus keys instead. `com.oplus.aod` can be disabled when AOD is not wanted.

### Color mode / saturation
Oplus color mode is controlled by two settings keys managed by the Settings app:
`secure oplus_customize_color_mode` (enum) and `system display_color_mode` (render intent).
The display HAL only advertises color modes `[0, 7, 9]`; "vivid"/"AMOLED" are Oplus
settings levels, not HAL modes. Extra saturation is a read-only-at-startup prop:
```sh
# vendor/build.prop (baked)
persist.sys.sf.color_saturation=1.15
# forced every boot because Settings rewrites the keys
settings put secure oplus_customize_color_mode 0    # VIVID
settings put system display_color_mode 256          # VIVID render intent
```
Do not set `6`/`259` for vivid; those are COLORFUL_TWO and get normalized back to natural.

**Vivid mode (the setting that actually sticks):** `oplus_customize_color_mode` enum from
Settings (`ColorModeFragment`): `0` VIVID, `1` SOFT, `2` ADAPTIVE, `3` CINEMA,
`4` COLORFUL, `6` COLORFUL_TWO, `9` CUSTOM. The matching render intent for
`display_color_mode` is VIVID `256`, SOFT `257`, COLORFUL/AMOLED `259`.
Do not treat `0` as "unset": it is VIVID. Settings rewrites both keys at boot, so force
`oplus_customize_color_mode=0` and `display_color_mode=256` every boot if vivid is the
wanted default; setting `6`/`259` gets normalized and colors revert to natural.

### Rounded corners doubled
**Symptom:** app windows, the launcher and SystemUI draw a software rounded corner that does
not follow the panel, leaving a dark wedge/step inside the bezel corner (most visible while an
app opens or closes, and in fullscreen apps).

**Cause:** the display corner radius is a *framework* resource, not a launcher one.
`framework-res` ships `dimen/rounded_corner_radius` (plus `_top`/`_bottom`) as `0dp`;
WindowManager clips every window with it and SystemUI draws its `ScreenDecorOverlay` masks with
it. A port inherits the donor's framework resource overlay from `/my_product/overlay`
(`android_framework_res_overlay.display.product.<id>.apk`, target `android`, priority 700),
which carries the donor panel radius (76 px on the OnePlus Pad 2 donor). ruan's panel corners
are effectively square, so that radius draws a second, larger curve inside the bezel.

Do not look for the fix in the launcher overlay: its `*_corner_radius` dimens are widget-level
only (`color_menu_option_corner`, `coui_bottom_sheet_bg_*_corner_radius`).

**Fix (ROM level, no root module):**
- build a static RRO targeting `android` with a priority above the donor overlay (9999)
- set `rounded_corner_radius`, `rounded_corner_radius_top`, `rounded_corner_radius_bottom` to
  `0px`, and `rounded_corner_content_padding` to `25px`
- place it in `/my_product/overlay/` (same partition as the donor overlay) and flash a rebuilt super
- verify with `dumpsys overlay` that it is enabled and applied

**Anti-pattern:** copying the donor radius "because the donor looks fine" — that value belongs
to the donor panel, not the target panel. Setting it to 0 lets the physical panel do the only
rounding, which is what the target shipped with.

## Input / lockscreen

### 4-digit PIN shows 6 dots / lockout risk
**Cause:** framework/SystemUI PIN-length logic mismatch (hardcoded length / missing settings key / OEM auth dependency).
**Fix pattern:**
- restore stock keyguard PIN-length logic where patched incorrectly
- sync PIN length settings/locksettings values used by keyguard
- test 4-digit, 6-digit, and alphanumeric paths before release

**ruan/Oplus 17 solution (no root daemon):**
- `oplus-services.jar`, `LockSettingsServiceExtImpl.getLockPasswordMinLength`: NOP the `if-ne v2, v1` comparison so `OplusAuthCheck` stops rejecting SystemUI/Settings callers.
- `persist.sys.ls.ui_type=1` in `build.prop` and boot defaults, so keyguard uses the dynamic 4/6-digit path.
- SystemUI `classes3.dex`, `OplusKeyguardAbsKeyInputViewController.isAutoConfirmation` at offset `0x4208f4`: restore the stock field read so the Settings Quick Unlock switch can enable auto-confirm.
- Keep the dex SHA-1/Adler-32 and ZIP CRC updated when byte-patching.

### Double-tap to sleep/wake
**Cause:** OEM gesture keys split across `global/secure/system`; missing key defaults disable native gesture path.
**Fix:** set required gesture keys consistently and avoid high-latency shell polling hacks.

**ruan notes:**
- The NVT touch driver arms gestures through a synthetic input event (`type=0 code=1 value=5`) written to the touch event node; the vendor `dt2w_daemon` re-arms it in a loop. A 1 s loop caused constant `nvt_gesture_switch` spam and suspend aborts, and DT2W kept working with the daemon stopped, so it is kept stopped at boot.
- Touch idc sets `device.wake=0` and `touch.wake=0`, so the release event of a tap does not wake the device again right after DT2S.
- `dt2w_service.sh` and `dt2s.sh` are no-op stubs and the legacy init service is `disabled`.

## Audio / calls

### No in-call audio or mic
**Cause:** tablet voice routing pointed at missing earpiece path / wrong mixer/policy routing.
**Fix:** route voice call/communication to speaker + built-in mics in mixer/policy configs; verify with real call and recording.

## Connectivity

### Wi-Fi/Bluetooth unstable
**Causes:** missing/incorrect firmware config, wrong Wi-Fi/BT overlay config, broken modem/firmware mounts.
**Fix:** keep device vendor firmware/config chain; tune only with evidence.

### Cellular on wrong SKU
`ruan` = 5G/cellular, `dizi` = Wi-Fi. Do not force telephony behavior on `dizi`; avoid RIL retry loops.

### SMS send fails (radio in service)
**Symptoms:** default SMS app set, permissions granted, radio registered, but send fails.
**Observed causes:**
- framework `SmsPermissions` rejects caller as not default SMS app
- provider persistence failure (`couldn't persist message into the db`)
- IMS SMS path selected but not delivering
- OEM permission interceptor/security app interfering
**Debug:**
```sh
logcat -b all | grep -E "SmsPermissions|SmsDispatchersController|SEND_SMS|SMS_SENT|SmsProvider|ImsSmsDispatcher|SecurityPermission"
```
**Fix rule:** patch the proven framework/provider/routing layer; do not claim fixed until real send/receive passes and logs show success.

**Reference evidence:** the `device_xiaomi_ruan-6.6` project documents SMS, calls,
and IMS as working on AxionOS 2.9 and crDroid 17. That means the ruan hardware,
modem, and vendor stack can do SMS. When an OEM port fails, the fault is almost
always in the ported framework/telephony configuration, not the device. Diff the
telephony-related config against that tree before patching smali.

### DisplayPort over USB-C
The reference 6.6 tree lists DisplayPort over USB-C as not working. Do not spend
bring-up time on it unless the donor explicitly requires it; document it as a
known limitation.

### Strand / blur / performance layer
Strand (see [`SOURCES.md`](SOURCES.md)) is optional and post-boot. It requires:
- `vendor/strand` synced and inherited in the device makefile;
- `patches/frameworks/native/*` for the blur filter;
- device SELinux policy for `strandd`;
- a system_ext compat ignore file declaring `new_objects`;
- APEX keys generated per ROM tree and backed up.

Without the policy/keys/compat work it will fail to start or update. Never make
first boot depend on it.

## Settings / OEM features

### Privacy password / account link broken
**Cause:** missing OEM TEE/crypto service or settings gate.
**Fix:** patch the specific gate or provide a documented safe shim; do not fake hardware-backed security.

### Missing/dead OEM features
If an APK/service/provider is absent, disable the entry cleanly (config/overlay/settings) instead of leaving broken UI and log spam.

## Release discipline

- dirty flash by default; clean flash only when needed
- never `fastboot -w`
- bake fixes into images; no root-module dependency for shipped ROM
- every fix needs before/after evidence
- keep public docs free of secrets/IDs/local paths/convo exports
