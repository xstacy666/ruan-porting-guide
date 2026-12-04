# AI Agent Runbook — Any Donor ROM -> Quiet Bootable Fixed ROM

This is the executable playbook for an AI coding/porting agent. It is written to be deterministic.

## 0. Safety contract

### Allowed without asking (local workspace only)
- read donor/target images and trees
- extract/inspect images
- edit files under the workspace/repo
- build EROFS/super images locally
- run static checks (`file`, `stat`, `sha256sum`, `fsck.erofs`, `lpdump`, `grep`, smali diff)
- generate flash scripts and evidence reports

### Never do automatically
- flash a connected device
- run `fastboot -w`
- wipe userdata / format partitions
- delete target partitions
- run destructive shell commands from donor docs
- handle or print secrets/tokens
- claim a test passed without command output

### Required human gate
A human reviews and executes:
- any `fastboot` command
- any `make_f2fs`/`mkfs`/wipe/format
- any `adb shell su` command that mutates device state
- any release publication

## 1. Inputs

The agent must receive:

```yaml
donor:
  path: <image/zip/payload dir>
  name: <rom name>
  version: <build>
  android: <version/sdk>
  device: <donor device/codename>
target:
  device: ruan|dizi
  baseline_dir: <known-good images>
  known_good_booted: true
artifacts:
  work_dir: <workspace>
  out_dir: <workspace>/out
```

If any required input is missing, stop and ask for it.

## 2. Output contract

The agent produces:

- `manifest.yaml` (filled)
- patched trees (local)
- rebuilt images in `out/`
- `SHA256SUMS`
- `flash_plan.bat` / `flash_plan.sh` (human-reviewed, not auto-executed)
- `evidence-report.md`
- `known-bugs.md`
- `validation-matrix.md` result (PASS/FAIL per row)

## 3. State machine

```text
INTAKE -> COMPATIBILITY -> EXTRACT -> BASELINE INVENTORY -> PLAN
  -> PATCH -> PACK -> STATIC VERIFY -> HUMAN FLASH -> BOOT TRIAGE
  -> FIX LOOP -> VALIDATE -> RELEASE PACK
```

No skipping gates.

## 4. Phase details

### Phase A — INTAKE
1. Hash all donor inputs.
2. Identify donor format (payload.bin, super.img, sparse/raw, split partitions, OTA zip).
3. Read donor props:
   - `system/build.prop`
   - `system_ext/build.prop`
   - `product/build.prop`
   - `vendor/build.prop` (inspection only)
4. Record device class, SDK, ABI, security patch, build fingerprint.
5. Create manifest from template.

**Gate A:** manifest exists; hashes recorded.

### Phase B — COMPATIBILITY
1. Score G1-G10 from `DONOR_COMPATIBILITY.md`.
2. Pick strategy:
   - **S1 system-side UX** (default): device boot/vendor_boot/dtbo/vbmeta/vendor/vendor_dlkm/odm + donor system/system_ext/product.
   - **S2 GSI-like**: device boot chain + donor system image only.
   - **S3 same-platform full port**: rare; only when same SoC/vendor/boot chain family proven.
3. Write go/no-go.

**Gate B:** no critical FAIL. If FAIL, stop with report.

### Phase C — EXTRACT
1. Extract donor payload/images into `donor/`.
2. Extract baseline target images into `target/`.
3. Unpack EROFS/ext4 images into `trees/`.
4. Preserve `file_contexts`, `fs_config`, partition mount points.
5. Inventory large apps/framework jars/services.

**Gate C:** trees readable; mount points known.

### Phase D — BASELINE INVENTORY
Collect from baseline:

- partition sizes and super layout (`lpdump`)
- `fstab*`, init rc, VINTF manifests
- `build.prop` identity/SKU/feature flags
- overlay list
- privileged apps and permissions
- audio/display/wifi/telephony config locations

**Gate D:** baseline inventory committed to workspace notes.

### Phase D2 — REFERENCE DIFF

Before planning, compare the baseline/donor against the known-good reference
trees in [`SOURCES.md`](SOURCES.md):

- `device_xiaomi_ruan-6.6` / `BoardConfig.mk`: partition sizes, EROFS, header v4,
  cmdline, `AB_OTA_PARTITIONS`, dynamic group.
- `device_xiaomi_ruan-6.6` / `configs/audio`, `configs/hidl`: audio and VINTF.
- `device_xiaomi_ruan-6.6` / `manifest/ruan.xml`: exact project set.
- `device_xiaomi_ruan-kernel-6.6`: prebuilt Image/dtb + stock 5.10 modules.
- `vendor_xiaomi_ruan-6.6`: matching vendor blobs.
- `strand`: optional performance layer; integrate only after boot.

Record differences that could explain boot/hardware failures. Do not copy a
reference tree over a donor blindly; use it as evidence.

**Gate D2:** differences reviewed; each unexplained difference added to the plan.

### Phase E — PLAN
Produce a concrete patch plan before editing:

- files to copy from donor
- files to keep from device
- files to delete/disable
- props to set
- overlays to add/remove
- SELinux contexts expected
- boot-critical risks

Map every planned change to a validation row in `VALIDATION_MATRIX.md`.

**Gate E:** human-readable plan exists.

### Phase F — PATCH
Apply smallest viable patch set.

Mandatory checks:
- no donor `vendor` copied over device vendor unless explicitly justified
- no `fastboot -w` in scripts
- userdata formatting uses F2FS encryption flags
- permissions normalized
- `file_contexts` covers new paths
- no personal paths/tokens/secrets

Use `PATCH_RECIPES.md`.

**Gate F:** static diff review complete.

### Phase G — PACK
1. Build EROFS images for changed logical partitions.
2. Build `super.img` with device layout.
3. Keep device boot chain images unless intentionally rebuilt.
4. Generate SHA-256SUMS.
5. Generate human flash plan script.

**Gate G:** `fsck.erofs`/`lpdump`/size checks pass.

### Phase H — STATIC VERIFY (before human flash)
Run all local checks:

```sh
file out/*.img
sha256sum out/*.img
fsck.erofs out/system.img        # as applicable
lpdump out/super.img
stat -c '%n %s' out/super.img
```

Check:
- raw super size == board super size
- sparse header present when expected
- vbmeta images present
- flash plan has no `-w`
- flash plan flashes both slots where required
- no missing partition images referenced by script

**Gate H:** static verification report PASS.

### Phase I — HUMAN FLASH
Agent provides:
- exact files
- SHA-256SUMS
- flash plan
- expected prompts/failure modes
- rollback instructions

Human flashes and returns:
- flash log
- `getvar all`
- first boot logcat (or recovery log)

### Phase J — BOOT TRIAGE
If boot fails, classify before changing anything:

| Symptom | First evidence |
|---|---|
| bootloader loops | fastboot getvar, slot, AVB state |
| kernel panic / dtbo issue | pstore/ramoops/dmesg |
| mount failure | init logcat, fstab, `unable to mount` |
| encryption/data mount fail | vold, fstab, FBE flags, userdata fs type |
| SystemServer crash | `AndroidRuntime`, `FATAL EXCEPTION`, Java stack |
| UI black screen | surfaceflinger, bootanim, SystemUI, display hal |
| boot completes but unusable | services/dumpsys for subsystem |

Then fix the lowest broken layer.

### Phase K — FIX LOOP
For every bug:

1. write failing observation (symptom + evidence)
2. identify owning layer
3. make smallest fix
4. record exact files changed
5. rebuild affected images only
6. static verify
7. request human flash/test
8. mark PASS only with evidence

Never batch unrelated fixes before a bootable baseline exists.

### Phase L — VALIDATE
Run `VALIDATION_MATRIX.md`. Every row gets PASS/FAIL/BLOCKED + evidence.

### Phase M — RELEASE PACK
Only after validation:

- final image hashes
- flash script (human-run)
- known bugs
- changelog
- device/SKU/donor metadata
- no secrets/private data

## 5. Decision rules

### When to keep device partition
Keep device `vendor`, `vendor_dlkm`, `odm`, `boot`, `vendor_boot`, `dtbo` by default.

### When to take donor partition
Take donor `system` first. Take `system_ext`/`product` only when compatible and needed.

### When to stop
Stop and report if:
- critical gate fails
- super cannot fit required partitions
- VINTF incompatible with no viable patch
- repeated boot failure with no new evidence
- fix requires unavailable proprietary firmware
- requested action would destroy user data without explicit human instruction

## 6. Evidence minimum

For "bootable":
- boot-complete command output
- no SystemServer restart loop in logcat

For "quiet":
- 5-minute logcat sample after boot complete
- top repeating tags/errors summarized
- explicit allowlist for benign noise

For "fixed":
- validation matrix row evidence for each subsystem claimed

## 7. Anti-hallucination rules

- Do not say "should work" as PASS.
- Do not say "fixed" without before/after evidence.
- Do not claim 120 Hz unless active display mode is 120.
- Do not claim SMS works unless a real send/log shows success path.
- Do not claim Wi-Fi works unless scan/connect survives reboot.
- Do not claim SELinux enforcing unless `getenforce` says Enforcing.
