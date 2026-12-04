# Debugging Playbook

Use symptom -> evidence -> root cause -> smallest fix -> rebuild -> retest.

## Evidence capture kit

Run these after every boot attempt (human-run):

```sh
adb wait-for-device
adb shell getprop > logs/getprop.txt
adb shell getenforce > logs/selinux.txt
adb logcat -b all -d -v threadtime > logs/logcat_all.txt
adb shell dmesg > logs/dmesg.txt 2>/dev/null || true
adb shell dumpsys display > logs/dumpsys_display.txt
adb shell dumpsys activity services > logs/dumpsys_services.txt
adb shell dumpsys package > logs/dumpsys_package.txt
adb shell dumpsys telephony.registry > logs/telephony.txt
adb shell dumpsys wifi > logs/wifi.txt
adb shell cmd overlay list > logs/overlays.txt
adb shell settings list global > logs/settings_global.txt
adb shell settings list secure > logs/settings_secure.txt
adb shell settings list system > logs/settings_system.txt
```

If no adb, collect from recovery:
- `/sys/fs/pstore/*` (ramoops)
- recovery log
- last_kmsg
- dropbox/tombstones after boot if accessible

## 1. Bootloader / fastboot failures

### `fastboot flash super` fails / hangs
Evidence:
- `fastboot getvar is-userspace`
- `fastboot getvar all`
- error text

Causes/fixes:
- wrong mode (bootloader fastboot on this device can reject/hang super) -> reboot to fastbootd.
- USB hub split-transaction issue -> direct USB.
- image too large/wrong sparse -> verify raw size and `lpdump`.
- missing partition in current mode -> confirm partition table.

### AVB `Failed to find AVB_MAGIC`
Cause: fastboot flag syntax/version mismatch or wrong vbmeta image.
Fix: use package vbmeta images; do not invent flags.

## 2. Bootloop at logo

### Mount/VINTF/init failure
Evidence: logcat shows `init:` errors, `Unable to mount`, `VINTF`, `ld.config`.

Checks:
- fstab entries match actual partitions/fs type
- logical images are EROFS
- vendor/system VINTF compatible
- required libs present

Fix: keep device vendor/odm; align donor system to device VINTF.

### SystemServer crash
Evidence:
```sh
grep -n "FATAL EXCEPTION" logs/logcat_all.txt
grep -n "AndroidRuntime" logs/logcat_all.txt
```

Common causes:
- bad permission/owner on APK/jar
- missing privileged permission whitelist
- missing overlay/resource
- incompatible smali/framework patch
- missing OEM service dependency

Fix: revert last framework change; restore file permissions; add missing dependency or disable feature.

### Wrong userdata format
Evidence: `vold` errors, `encrypt`/FBE mount failure, boot to recovery.

Cause: userdata formatted ext4.
Fix: backup, format userdata as F2FS with encryption flags (human action).

## 3. Boots but `/sdcard` missing

Evidence:
```sh
adb shell sm list-volumes
adb shell ls -la /data/media/
adb logcat -b all -d | grep -i -E 'vold|MediaProvider|StorageManager|FuseDaemon'
```

Common cause: `/data/media/0` wrong SELinux label (`unlabeled`).

Fix (human/root shell, only after diagnosis):
- stop media/vold as appropriate
- remove bad `/data/media/0`
- `restorecon -R /data/media` or recreate with correct context
- let vold recreate

Do not `fastboot -w`.

## 4. Black screen / no UI

Evidence:
- bootanim process?
- surfaceflinger running?
- `dumpsys SurfaceFlinger` / `dumpsys display`

Causes:
- wrong DTBO/kernel/vendor display stack mismatch
- bad SystemUI/overlay resource crash
- wrong density causing layout failure (rare)

Fix: keep device dtbo/vendor_dlkm/kernel; revert SystemUI/framework overlays.

## 5. Launcher overlap / phone layout

Evidence:
- screenshot
- `dumpsys window | grep -i launcher`
- `cmd overlay list | grep launcher`
- launcher grid settings

Cause: missing tablet launcher overlay/metrics.
Fix: restore tablet overlay, enable it, clear launcher layout cache, restart launcher.

## 6. Refresh rate stuck (60/90)

Evidence:
```sh
adb shell dumpsys display | grep -i -E 'refreshRate|mBaseDisplayInfo|DisplayMode'
adb shell settings list secure | grep refresh
adb shell settings list system | grep refresh
adb shell getprop | grep -i refresh
```

Causes:
- user setting value wrong
- min/max refresh props
- OEM VRR/OTI power-off policy
- display mode not applied

Fix: set device-proven keys, verify after reboot and after screen off/on.

## 7. No Wi-Fi

Evidence:
```sh
adb shell dumpsys wifi | grep -i -E 'enabled|state|supplicant'
adb shell getprop | grep wlan
adb logcat -b all -d | grep -i -E 'wlan|WiFi|supplicant|firmware|cnss'
```

Causes:
- firmware/modem mount broken
- missing vendor configs
- wrong MAC/NVRAM path
- SELinux denial

Fix: keep device vendor/firmware/modem mount chain.

## 8. No sound / bad call audio

Evidence:
```sh
adb shell dumpsys media.audio_policy
adb shell dumpsys audio
adb logcat -b all -d | grep -i -E 'audio|AudioFlinger|audioserver|route|voice'
```

Causes:
- wrong audio policy/mixer path
- wrong usecase routing (tablet speaker/mic)
- HAL mismatch

Fix: use device audio configs; patch policy only with evidence.

## 9. Camera fail

Evidence: logcat for `camera`, `CamX`, `ChiX`, provider crashes.

Cause: vendor camera HAL/ISP config mismatch.
Fix: keep device vendor/odm camera stack.

## 10. Cellular/SMS issues (ruan)

### Radio dead
Check SIM, APN, telephony registry, radio props, vendor ril stack.

### SMS fails but radio in service
Capture:
```sh
adb logcat -b all -d | grep -E "SmsApplication|SmsPermissions|SmsDispatchersController|SEND_SMS|SMS_SENT|ImsSmsDispatcher|SmsProvider|SecurityPermission"
```

Known pattern:
- role holder/default SMS app wrong
- `SmsPermissions.isCallerDefaultSmsPackage` false
- provider cannot persist outgoing row
- IMS SMS path selected but not delivering
- OEM permission interceptor blocks/denies

Fix at the proven layer only. Do not remove telephony module hacks that break calls.

## 11. SELinux denial storms

Evidence:
```sh
adb logcat -b all -d | grep 'avc: '
```

Fix:
- correct file context (`chcon`/`restorecon` for test, file_contexts for release)
- minimal policy rule

No permissive release.

## 12. App crashes / missing features

Evidence:
- `adb logcat` stack trace
- missing package/service
- missing permission

Fix:
- install missing dependency
- restore priv-app permission xml
- disable dead feature cleanly

## Fix loop discipline

1. one symptom
2. one root cause
3. one smallest fix
4. rebuild only affected image
5. static verify
6. human flash
7. capture after-log
8. mark PASS/FAIL

No "shotgun" multi-fix when baseline is not booting.
