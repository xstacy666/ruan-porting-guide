# Image Packaging

This phase turns patched trees into flashable images. Errors here cause "No such file or directory" super flashes, mount failures, bootloops, or silent AVB rejection.

## 1. Inputs required

- patched trees in `work/trees/port/`
- correct `file_contexts` per partition
- device super layout facts from `DEVICE_PROFILE.md` and baseline `lpdump`
- board super size: `9126805504`
- dynamic partition size: `9122611200` (super minus 4 MiB)
- known-good boot chain images (unless rebuilt intentionally)

Reference values from `device_xiaomi_ruan-6.6`:

```text
logical partitions : product system system_ext odm vendor vendor_dlkm
filesystem         : erofs for all six
group              : qti_dynamic_partitions
boot header        : 4
kernel image       : Image
ramdisk            : lz4
```

## 2. Build EROFS logical partitions

Use EROFS with lz4hc compression (device expects EROFS). Example:

```sh
mkfs.erofs -zlz4hc,9 -C4096 \
  --mount-point=system \
  --file-contexts=work/trees/base/system/etc/selinux/plat_file_contexts \
  --fs-config-file=work/meta/system_fs_config \
  work/out/system.img work/trees/port/system
```

Repeat for `system_ext`, `product`, `odm`, `vendor_dlkm` as needed.

Rules:
- mount point must match partition (`/system`, `/system_ext`, etc.)
- use matching file_contexts
- keep reproducible timestamps where practical
- do not pack host junk (`.DS_Store`, editor backups)

## 3. Validate EROFS images

```sh
fsck.erofs work/out/system.img
file work/out/system.img
stat -c '%n %s' work/out/system.img
```

Mount/read check if possible.

## 4. Build super.img

Use `lpmake` with the exact device layout. Do not guess sizes.

Collect from baseline:

```sh
lpdump work/target/super.raw.img > work/logs/base-super.lpdump.txt
```

Important:
- include metadata slots/count expected by device
- include all required logical partitions
- raw super size must be exactly `9126805504`
- sparse output is normal for flashing

Sanity checks:

```sh
file work/out/super.img
lpdump work/out/super.img > work/logs/out-super.lpdump.txt
simg2img work/out/super.img work/out/super.raw.img
stat -c '%n %s' work/out/super.raw.img
```

Expected raw size:

```text
9126805504 work/out/super.raw.img
```

If mismatch, do not flash.

## 5. LpMetadata gotcha

If you ever parse or patch LP metadata manually, `LpMetadataPartition` contains a 4-byte `attributes` field at offset 36. Correct unpack shape:

```python
attrs, first_extent_index, num_extents, group_index = struct.unpack('<IIII', pdata[36:52])
```

Wrong shape shifts extents and can map one partition over another (classic bootloop / missing system).

## 6. Boot images

Default: reuse known-good device `boot.img`, `vendor_boot.img`, `dtbo.img`.

Only rebuild boot images when:
- you intentionally changed kernel/ramdisk
- you need cmdline/fstab/AVB changes
- you have a tested kernel build

If rebuilding:

```sh
# conceptual; use device-specific mkbootimg args
mkbootimg --header_version 4 --pagesize 4096 ...
```

Validate:
- header version 4
- ramdisk present and LZ4-compressed
- dtb/boot layout matches device expectation
- kernel/vendor module CRC compatibility preserved
- kernel cmdline includes `module.ignore_loads=1` when using the 6.6 kernel
  with stock 5.10 vendor modules

## 7. AVB / vbmeta

For modified images on an unlocked test setup, vbmeta may need verification disabled depending on image signing.

Common pattern:

```sh
fastboot flash vbmeta_a vbmeta.img
fastboot flash vbmeta_b vbmeta.img
fastboot flash vbmeta_system_a vbmeta_system.img
fastboot flash vbmeta_system_b vbmeta_system.img
```

If the bootloader rejects with AVB magic / invalid image errors when using patch flags, use the prebuilt vbmeta images known for the package and document the exact behavior.

Never disable verification silently in release notes; state it.

## 8. Hashes and manifest

```sh
cd work/out
sha256sum *.img > SHA256SUMS
```

Record in manifest:
- input hashes
- output hashes
- build commands
- tool versions
- super raw size

## 9. Packaging

Recommended release layout:

```text
release/
  boot.img
  vendor_boot.img
  dtbo.img
  vbmeta.img
  vbmeta_system.img
  super.img
  SHA256SUMS
  flash.bat
  flash.sh
  README.txt
  known-bugs.md
```

Rules:
- no local paths in scripts
- no secrets/tokens
- no personal logs
- include dirty-flash vs clean-flash note
- include rollback note

## 10. Pre-flash static checklist

- [ ] all image files present
- [ ] checksums match
- [ ] super raw size correct
- [ ] `lpdump` shows expected partitions
- [ ] `fsck.erofs` clean
- [ ] flash script has no `fastboot -w`
- [ ] flash script handles fastbootd fallback for super
- [ ] both slots handled as intended
- [ ] vbmeta files included
- [ ] known-good rollback package available
