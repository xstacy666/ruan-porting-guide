# Checklist

## Preflight

- [ ] Donor ROM identified (name/version/SDK/device class)
- [ ] Donor input hashes recorded
- [ ] Target SKU chosen (`ruan` or `dizi`)
- [ ] Baseline known-good package available
- [ ] `manifest.yaml` created
- [ ] Compatibility gates scored (G1-G10)
- [ ] Go/no-go recorded
- [ ] Rollback package available

## Extraction / tree

- [ ] Donor extracted read-only
- [ ] Baseline extracted read-only
- [ ] Port tree copied from baseline
- [ ] Donor imports selected and documented
- [ ] Device vendor/odm/vendor_dlkm kept (unless justified)
- [ ] file_contexts/fs_config located
- [ ] Permissions normalized (0755 dirs, 0644 files, 0755 bins)
- [ ] No secrets/personal paths in tree

## Patch

- [ ] Each change mapped to validation row
- [ ] Props reviewed (identity, tablet characteristics, SKU)
- [ ] Overlays reviewed/enabled plan
- [ ] Dangerous OEM services disabled or dependencies included
- [ ] SELinux labels planned for new files
- [ ] No `fastboot -w` in scripts
- [ ] No destructive commands in automation

## Packaging

- [ ] EROFS images built
- [ ] `fsck.erofs` passed
- [ ] `super.img` built with correct layout
- [ ] `lpdump` shows expected partitions
- [ ] raw super size is `9126805504`
- [ ] boot/vendor_boot/dtbo/vbmeta present
- [ ] output hashes recorded
- [ ] flash plan generated

## Human flash

- [ ] Human reviewed flash plan
- [ ] Hashes verified
- [ ] `fastboot getvar all` captured
- [ ] boot chain flashed
- [ ] vbmeta flashed
- [ ] correct slot set
- [ ] super flashed (fastbootd fallback used if needed)
- [ ] flash log saved

## First boot

- [ ] ADB connected / boot completed
- [ ] `getenforce` checked
- [ ] logcat captured
- [ ] no SystemServer crash loop
- [ ] `/sdcard` works
- [ ] display/touch/launcher usable

## Validation

- [ ] Validation matrix completed
- [ ] Quiet-log check completed
- [ ] Known bugs documented
- [ ] Evidence report written

## Release

- [ ] SHA256SUMS included
- [ ] flash script tested for syntax / no wipe
- [ ] README/notes include dirty/clean flash guidance
- [ ] rollback instructions included
- [ ] no secrets/serials/personal data
- [ ] known bugs listed honestly
