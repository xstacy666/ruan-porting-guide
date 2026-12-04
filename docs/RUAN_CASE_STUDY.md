# ruan/dizi Case Study (Sanitized)

Sanitized engineering notes from a real ColorOS/OPlus-style bring-up on Redmi Pad Pro 5G (`ruan`) / POCO Pad (`dizi`, SM7435). Use as patterns, not as blind fixes.

No device serials, personal IDs, tokens, private logs, or local paths are included.

## 1. Bootloop at logo (PS_HOLD reset)

- **Symptom:** boots to logo, then resets.
- **Root causes:** bad APK/jar permissions (`0600/0660`) causing SystemServer/package manager failure; broken `super` metadata packing (missing LP metadata `attributes` field) mapping partitions incorrectly.
- **Fix:** normalize permissions before packing; rebuild super with `lpmake`; preserve LP metadata field layout.

## 2. Recovery cannot unmap dynamic partitions

- **Symptom:** OrangeFox fails with "Unable to unmap dynamic partitions".
- **Cause:** mapper name/suffix confusion.
- **Fix:** avoid recovery unmap workflows; use direct F2FS format command when clean flash is required.

## 3. Wrong userdata format -> bootloop

- **Symptom:** early boot then recovery loop after clean flash.
- **Cause:** userdata formatted ext4 (e.g. by `fastboot -w`) but fstab expects F2FS + metadata encryption flags.
- **Fix:** never `fastboot -w`; format userdata with:
  ```sh
  make_f2fs -f -g android -O encrypt,extra_attr,project_quota,quota,casefold -C utf8 /dev/block/by-name/userdata
  ```

## 4. Fastboot hangs / `super` flash fails

- **Symptom:** fastboot commands hang or super write fails in bootloader fastboot.
- **Cause:** Xiaomi ABL fastboot instability (USB hub/split transactions) and limited dynamic-partition handling.
- **Fix:** direct USB when possible; flash boot chain as needed; reboot to fastbootd for `super`.

## 5. Refresh rate / OTI touch-idle issue

- **Symptom:** stuck at 60/90 Hz, drops after screen off.
- **Cause:** OEM VRR/OTI policy and refresh settings.
- **Fix:** verify with `dumpsys display` active mode; apply device-proven settings/props; retest after reboot and screen-off/on. Do not claim fixed without active-mode evidence.

## 6. Privacy password / account link broken

- **Symptom:** options greyed out or link action closes.
- **Cause:** missing OEM TEE/crypto HAL or settings gate.
- **Fix:** patch the specific gate or provide a documented safe shim. Do not claim hardware-backed security exists when it does not.

## 7. Panel corner double-rounding

- **Symptom:** black software corners over rounded hardware corners.
- **Fix:** ship/enable a corner overlay with appropriate radius.

## 8. PIN length / lockscreen mismatch

- **Symptom:** 4-digit PIN configured but UI expects 6 digits / no enter key.
- **Cause:** hardcoded/SystemUI keyguard PIN-length logic and mismatched settings/locksettings values.
- **Fix:** restore stock logic or patch consistently; sync relevant settings; test 4-digit, 6-digit, and alphanumeric PIN.

## 9. In-call audio / mic routing

- **Symptom:** no speaker/mic during calls or VoIP.
- **Cause:** wrong mixer/policy routing (earpiece path on tablet) or HAL mismatch.
- **Fix:** keep device audio HAL/config chain; route voice call/communication to tablet speakers and built-in mics; validate with real call.

## 10. Wi-Fi / Bluetooth instability

- **Symptom:** scan/connect drops, BT audio stutter.
- **Cause:** firmware/config mismatch, bad overlays, broken firmware mounts.
- **Fix:** keep device vendor firmware/config; change one parameter at a time with logs.

## 11. Cellular on ruan only

- **Symptom:** no mobile data/calls, or RIL retry loop on Wi-Fi SKU.
- **Cause:** eUICC assumptions, SKU mismatch, bad APN/carrier config.
- **Fix:** keep telephony components SKU-aware (`ruan` vs `dizi`); do not force cellular features on `dizi`.

## 12. Missing feature entries / dead OEM services

- **Symptom:** settings entry missing/broken, widget fails to load, feature crashes.
- **Cause:** missing APK/provider/service dependency or broken intent target.
- **Fix:** either ship the dependency or disable the entry/config cleanly. No dead UI.

## 13. DT2S / gesture keys

- **Symptom:** double-tap to sleep does nothing.
- **Cause:** OEM gesture switches stored across namespaces (`global`/`secure`/`system`) and missing defaults.
- **Fix:** initialize required keys consistently; avoid polling shell loops.

## 14. `/sdcard` missing after boot

- **Symptom:** system boots but internal shared storage unavailable.
- **Cause:** `/data/media/0` wrong SELinux label; vold cannot create media storage.
- **Fix:** correct label/ownership, let vold recreate. Do not wipe userdata as first response.

## 15. Launcher overlap after port

- **Symptom:** home cards overlap; drawer may look normal.
- **Cause:** missing tablet launcher metrics overlay; stale layout cache.
- **Fix:** restore/enable tablet overlay; clear launcher layout cache keys; restart launcher.

## 16. SMS sends fail despite registered radio

- **Symptom:** default SMS app set, permissions granted, radio in service, but send fails.
- **Evidence pattern:** `SmsPermissions` rejects caller; provider persistence errors; IMS SMS path may not deliver.
- **Fix:** debug with full logcat around send; patch proven layer (role/default resolution, permission gate, provider, IMS/CS routing, OEM interceptor). Verify with real send/receive.
- **Cross-check:** the `device_xiaomi_ruan-6.6` reference project documents SMS,
  calls, and IMS as working on AxionOS 2.9 and crDroid 17. The hardware supports
  it; a failing OEM port is a framework/telephony integration problem.

## 16a. Kernel choice and the 6.6 module trick

- **5.10 baseline:** stock or caramel (`5.10.269`) with matching stock
  `vendor_dlkm` modules. Lowest risk.
- **6.6 baseline:** `6.6.57` kernel with **stock 5.10 `vendor_dlkm` modules kept**
  and `module.ignore_loads=1` on the cmdline. Vendor init still loads them; the
  kernel makes the loads succeed without loading. Keep `qca_cld3_qca6750.ko`
  present for Wi-Fi init, keep the vendor ramdisk module-free, and build
  userspace with `TARGET_KERNEL_VERSION := 5.10`.
- **Known cosmetic issue:** short grey screen at the Mi logo on the 6.6 tree.
- **Known limitation:** DisplayPort over USB-C not working on the 6.6 tree.

## 17. Release packaging lessons

- Keep EROFS for logical partitions.
- Verify raw `super` size matches board layout.
- Include SHA256SUMS and a human-run flash plan.
- Dirty flash default; clean flash only with explicit F2FS+encryption formatting.
- Bake fixes into images; avoid root-module-only "fixes" for shipped ROMs.
