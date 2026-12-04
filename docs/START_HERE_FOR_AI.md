# Start Here (for an AI agent)

If you were given this repo and a donor ROM, do this in order. Do not skip gates.

## Mission

Produce a **quiet, bootable, fixed** ROM for `ruan` (Redmi Pad Pro 5G) or `dizi` (POCO Pad / Wi-Fi) from the supplied donor ROM.

## Read order

1. `README.md` — definition of done + hard rules
2. `docs/DEVICE_PROFILE.md` — device truth
3. `docs/DONOR_COMPATIBILITY.md` — score the donor (GO/NO-GO)
4. `docs/SOURCES.md` — known-good ruan trees/kernels/vendor, what to borrow
5. `docs/AI_AGENT_RUNBOOK.md` — the full state machine
6. `docs/EXTRACTION_AND_TREES.md`
7. `docs/IMAGE_PACKAGING.md`
8. `docs/FLASHING_AND_RECOVERY.md`
9. `docs/PATCH_RECIPES.md`
10. `docs/DEBUGGING_PLAYBOOK.md`
11. `docs/SUBSYSTEM_BRINGUP.md`
12. `docs/VALIDATION_MATRIX.md`
13. `docs/CHECKLIST.md`

## First actions

```text
1. Copy templates/port-manifest.example.yaml -> work/manifest.yaml
2. Fill donor/target facts.
3. Hash inputs.
4. Score G1-G10. Write GO/NO-GO.
5. If NO-GO: stop with a report.
6. If GO: extract -> plan -> patch -> pack -> static verify.
7. Emit human flash plan. Do NOT flash.
8. After human flash + logs: triage/fix loop.
9. Complete validation matrix. Mark overall READY only with evidence.
```

## Non-negotiables

- Never run `fastboot -w`.
- Never transplant donor `vendor` blindly.
- Never flash automatically.
- Never claim PASS without evidence.
- Keep logical partitions EROFS; userdata F2FS+encryption when formatted.
- Ship fixes baked into images, not root-module-only hacks.

## What to ask the human for

- donor ROM path/hash
- target SKU (`ruan` or `dizi`)
- baseline known-good package
- whether data must be preserved (dirty flash default)
- flash logs / getvar / first boot logcat after each test
