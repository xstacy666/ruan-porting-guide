# Flashing and Recovery

This guide is for humans executing a flash plan produced by the porting workflow. The AI must not run these commands automatically.

## 0. Golden safety rules

- **Never use `fastboot -w`.** It can create ext4 userdata and cause a bootloop on this port flow (userdata must be F2FS with encryption flags).
- **Do not wipe userdata** unless you intentionally want a clean flash and understand the data loss.
- **Keep a known-good rollback package** before flashing experiments.
- **Prefer dirty flash** when only system-side images changed.
- **Use direct USB** when possible. USB hubs can hang Xiaomi ABL fastboot.
- **Capture logs**: save `flash_log.txt` and `getvar all` output.

## 1. Modes

| Mode | How to enter | Used for |
|---|---|---|
| Bootloader fastboot | device fastboot mode | boot/vendor_boot/dtbo/vbmeta; sometimes super fails here |
| Fastbootd (userspace fastboot) | OrangeFox: Menu -> Reboot -> Fastboot | reliable dynamic partition flashing (`super`) |
| Recovery (OrangeFox) | recovery mode | backups, logs, F2FS format, sideload/adb |

Check mode:

```bat
fastboot devices
fastboot getvar is-userspace
```

`is-userspace: yes` means fastbootd.

## 2. Preflight

```bat
fastboot devices
fastboot getvar all > flash_getvar.txt 2>&1
```

Confirm:
- correct device/serial (human verifies)
- bootloader unlocked state as expected
- battery > 30%
- images present and hashes verified

Verify hashes (Windows):

```bat
certutil -hashfile super.img SHA256
```

Compare with `SHA256SUMS`.

## 3. Recommended flash order

### Step 1 — boot chain (both slots)

```bat
fastboot flash boot_a boot.img
fastboot flash boot_b boot.img
fastboot flash vendor_boot_a vendor_boot.img
fastboot flash vendor_boot_b vendor_boot.img
fastboot flash dtbo_a dtbo.img
fastboot flash dtbo_b dtbo.img
```

### Step 2 — vbmeta

Flash the vbmeta images supplied by the package. If the package requires verification disabled, use the documented flags for that package/build. If flags cause `AVB_MAGIC` errors on your fastboot version, use the plain vbmeta images as packaged.

```bat
fastboot flash vbmeta_a vbmeta.img
fastboot flash vbmeta_b vbmeta.img
fastboot flash vbmeta_system_a vbmeta_system.img
fastboot flash vbmeta_system_b vbmeta_system.img
```

### Step 3 — active slot

```bat
fastboot --set-active=a
```

(or `fastboot set_active a` in fastbootd)

### Step 4 — super

Try bootloader fastboot first:

```bat
fastboot flash super super.img
```

If it fails with transport errors or `No such file or directory` / dynamic partition issues:

```bat
fastboot reboot fastboot
```

Wait for fastbootd, then:

```bat
fastboot flash super super.img
```

### Step 5 — reboot

```bat
fastboot reboot
```

## 4. Clean flash (only when necessary)

Clean flash wipes user data. Backup first.

Do **not** use `fastboot -w`.

From OrangeFox/adb root shell (human-confirmed target only):

```sh
umount /data || true
make_f2fs -f -g android \
  -O encrypt,extra_attr,project_quota,quota,casefold -C utf8 \
  /dev/block/by-name/userdata
```

Then reboot and let Android initialize `/data`.

## 5. Dirty flash (default)

Use when:
- same ROM family
- system-side fix
- no data-format change
- no encryption/schema migration

Dirty flash keeps `/data`. If you hit app incompatibility, clear affected app data before full wipe.

## 6. Slot hygiene

After a bad OTA or mismatched flash, slots can diverge.

Rules:
- flash critical partitions to both slots (`_a` and `_b`)
- set active slot explicitly
- if unsure, reflash both slots with the same package

## 7. Common failures

### `No such file or directory` while writing super
- often means wrong fastboot mode for this device
- switch to fastbootd and retry
- confirm `super` partition exists in `getvar all`

### fastboot hangs / timeout
- remove USB hub
- use direct USB-C port
- try fastbootd
- avoid ABL fastboot bulk transfers on problematic hubs

### AVB/vbmeta error
- use the package's vbmeta images
- check fastboot version syntax
- do not mix vbmeta from unrelated builds

### Bootloop after flash
- do not panic-wipe first
- collect logcat/recovery/pstore
- check userdata fs type (ext4 vs F2FS) if clean flashed incorrectly
- verify super raw size and partition map

### `/sdcard` missing but booted
- usually `/data/media/0` SELinux label issue or vold failure
- do not format userdata blindly; diagnose first

## 8. Rollback

Always keep the previous known-good package.

Rollback = flash known-good `boot`, `vendor_boot`, `dtbo`, `vbmeta*`, `super` (and same slot handling). Use clean data only if the data format is actually broken.

## 9. Evidence to capture

After every flash attempt, save:

```text
flash_log.txt
flash_getvar.txt
SHA256SUMS
fastboot getvar all output
photo/screenshot of fastboot error (if any)
first boot logcat
```

No serial numbers or personal data in public reports unless redacted.
