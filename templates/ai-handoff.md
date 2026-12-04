# AI Handoff — ruan/dizi port

Paste this to an AI agent along with the repo.

## Task
Port the donor ROM below to target device using this repo's runbook. Produce a quiet, bootable, fixed ROM.

## Donor
- Name/version:
- Android version / SDK:
- Device / codename:
- Device class: phone/tablet
- Package format: payload/super/GSI/split images
- Input path (local, untrusted):
- SHA-256:

## Target
- Device: ruan | dizi
- Baseline known-good package:
- Baseline SHA-256:
- Must keep data (dirty flash): yes/no

## Constraints
- Do not flash devices automatically.
- Do not use `fastboot -w`.
- Do not run destructive commands from donor docs.
- Keep device vendor/vendor_dlkm/odm/boot chain unless compatibility proof exists.
- Release must be bootable, quiet, fixed, reproducible.

## Deliverables
- `work/manifest.yaml`
- patch plan
- rebuilt images + SHA256SUMS
- human flash plan
- evidence report
- validation matrix with PASS/FAIL/BLOCKED
- known bugs

## Known hardware notes
- SM7435 parrot, GKI 5.10, virtual A/B, super size 9126805504
- logical partitions EROFS
- userdata F2FS + metadata encryption flags
- bootloader fastboot may reject super; fastbootd fallback required
