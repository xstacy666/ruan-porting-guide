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

## Data / storage

### Bootloop after userdata format
**Cause:** `fastboot -w` created ext4 userdata; ROM expects F2FS + metadata encryption flags.
**Fix:** never use `fastboot -w`. Format with:
```sh
make_f2fs -f -g android -O encrypt,extra_attr,project_quota,quota,casefold -C utf8 /dev/block/by-name/userdata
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

### Rounded corners doubled
**Cause:** software corner radius not matched to panel.
**Fix:** ship/enable a corner overlay with correct radius.

## Input / lockscreen

### 4-digit PIN shows 6 dots / lockout risk
**Cause:** framework/SystemUI PIN-length logic mismatch (hardcoded length / missing settings key / OEM auth dependency).
**Fix pattern:**
- restore stock keyguard PIN-length logic where patched incorrectly
- sync PIN length settings/locksettings values used by keyguard
- test 4-digit, 6-digit, and alphanumeric paths before release

### Double-tap to sleep/wake
**Cause:** OEM gesture keys split across `global/secure/system`; missing key defaults disable native gesture path.
**Fix:** set required gesture keys consistently and avoid high-latency shell polling hacks.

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
