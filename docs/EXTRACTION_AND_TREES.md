# Extraction and Tree Assembly

## 1. Identify donor package format

Common formats:

| Format | You see | Tool |
|---|---|---|
| Android payload OTA | `payload.bin`, `payload_properties.txt` | `payload-dumper-go` / `payload_dump` |
| Fastboot images | `super.img`, `boot.img`, `vendor_boot.img`, etc. | `simg2img`, `lpunpack`, `7z`/mount |
| Split super | `super.img.*` sparse chunks | `simg2img` on merged or `lpunpack` as supported |
| Raw partition dump | `system.img`, `vendor.img` | `file` + mount/extract |
| ROM source zip | mixed | inspect before extracting |

Always start read-only:

```sh
mkdir -p work/donor work/target work/trees work/out work/logs
sha256sum <all inputs> > work/logs/input.sha256
file *
```

## 2. Extract payload OTA

```sh
payload-dumper-go -o work/donor payload.bin
ls -lh work/donor
```

Verify expected images exist.

## 3. Handle sparse images

```sh
file system.img
# sparse image -> simg2img
simg2img system.img system.raw.img
```

For super:

```sh
simg2img super.img super.raw.img
lpdump super.raw.img > work/logs/super.lpdump.txt
```

## 4. Unpack dynamic partitions

Preferred: `lpunpack` on raw super.

```sh
mkdir -p work/donor/super
lpunpack super.raw.img work/donor/super
```

Or from individual partition images if already provided.

## 5. Extract filesystem trees

Use EROFS-capable tools. Keep permissions/xattrs.

Example with extract tools available in your environment:

```sh
fsck.erofs --extract=work/trees/donor/system work/donor/super/system_a.img
```

If mount is available:

```sh
sudo mount -t erofs -o loop,ro system_a.img /mnt/system
cp -a /mnt/system/. work/trees/donor/system/
```

If using `7z`/`erofsfuse`, verify xattrs/SELinux labels after extraction.

## 6. Baseline target tree

Extract the known-good ruan/dizi baseline the same way:

```text
work/trees/base/system
work/trees/base/system_ext
work/trees/base/product
work/trees/base/vendor
work/trees/base/odm
work/trees/base/vendor_dlkm
```

Do not mutate `base`; copy to `work/trees/port/` for edits.

## 7. Tree assembly strategies

### S1 — System-side UX port (default)
```text
port/system      <- donor system (filtered)
port/system_ext  <- donor system_ext (filtered) or base
port/product     <- donor product (filtered) or base
port/vendor      <- base vendor
port/vendor_dlkm <- base vendor_dlkm
port/odm         <- base odm
boot chain       <- base boot/vendor_boot/dtbo/vbmeta
```

### S2 — GSI-like
```text
port/system      <- GSI/system image
others           <- base
```

### S3 — Full donor (rare)
Only when same platform family and manifests/boot chain are proven.

## 8. What to copy / what to keep

### Keep from device baseline
- `vendor/` HALs, firmware references, vendor props, VINTF
- `vendor_dlkm/` modules
- `odm/` device-specific overlays/configs
- `vendor_boot` ramdisk
- `dtbo`
- `fstab*`
- low-level init scripts for hardware
- modem/ril/bluetooth/wifi firmware mount logic

### Candidate donor imports
- framework JARs/APKs (careful)
- Settings/SystemUI/Launcher resources (careful)
- fonts, media, sounds
- wallpaper/themes
- non-hardware apps
- OEM UX overlays after review

### High-risk donor imports
- `framework-res`, `services.jar`, `SystemUI.apk`, `framework.jar`
- `android.framework-res` overlays
- telephony/SMS providers
- keystore/auth/TEE clients
- permission controller
- bootclasspath jars

High-risk means possible bootloop. Change one at a time.

## 9. File context and config fs

Before packing, locate:

- `system/etc/selinux/plat_file_contexts`
- `vendor/etc/selinux/vendor_file_contexts`
- `product/etc/selinux/product_file_contexts` (if present)
- `system_ext/etc/selinux/system_ext_file_contexts`
- `config.fs` / fs_config

If you add new executables or services, labels must resolve.

## 10. Permission normalization

Run before packing:

```sh
# review commands only; run in workspace tree
find work/trees/port -type d -exec chmod 0755 {} +
find work/trees/port -type f -exec chmod 0644 {} +
```

Then restore executable bits for:
- `bin/*`, `xbin/*`
- `*.sh` intended as executables
- `init*.rc` service binaries referenced

Also ensure owner mapping is `0:0` in image build config.

## 11. Inventory outputs

Generate:

```sh
find work/trees/port/system -maxdepth 3 -type f > work/logs/tree-system.txt
find work/trees/port/product -maxdepth 3 -type f > work/logs/tree-product.txt
grep -R "^ro\." -n work/trees/port/*/build.prop > work/logs/props.txt
```

Save a diff summary against baseline:

```sh
diff -qr work/trees/base/system work/trees/port/system > work/logs/diff-system.txt || true
```
