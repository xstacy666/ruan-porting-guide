# Patch Recipes

Small, reviewable patches. Apply one class at a time and map each to a validation row.

## 1. Build.prop / product prop

### Identity / branding
Set deliberately:
- `ro.build.display.id`
- `ro.product.brand/manufacturer/model/device/name`
- `ro.build.version.release` / `sdk` / `security_patch`
- `ro.build.fingerprint` (only if needed; can affect certification)

### Tablet characteristics
```properties
ro.build.characteristics=tablet,nosdcard
```

### SKU (ruan vs dizi)
Keep SKU-specific telephony behavior aligned with hardware.
Never force cellular features on dizi.

### Refresh rate defaults (example pattern)
Only when verified on device; do not guess blindly:
```properties
# example placeholders - verify actual keys for your donor/base
# persist.vendor.display.default_refresh_rate=
# persist.vendor.display.primary.refresh_rate=
```
Prefer device-proven keys from baseline.

## 2. Overlay recipes

### Launcher tablet grid
If home screen overlaps or uses phone metrics:
- include tablet launcher metrics overlay
- enable it
- clear launcher layout cache keys only if needed
- restart launcher

Evidence: `dumpsys package` shows overlay, `cmd overlay list` enabled, screenshot/grid values sane.

### Rounded corners
Install/enable corner overlay matching panel.

### Framework resource fixes
Use RRO overlays for resource IDs/booleans/dimens before smali patching.

## 3. Init / boot scripts

Add scripts only with clear owner and trigger:
```rc
service myfix /system/bin/sh /system/bin/myfix.sh
    class late_start
    user root
    group root
    oneshot
    on property:sys.boot_completed=1
```

Rules:
- idempotent
- no infinite busy loops without sleep/backoff
- log to `log -t` or a controlled file during debug only
- remove before release unless necessary

## 4. SELinux

### Label new files
Add file_contexts entries for new executables/configs.

### Fix denials
From logcat/dmesg:
```text
avc: denied { read } for ... scontext=u:r:system_app:s0 tcontext=u:object_r:... tclass=file
```

Prefer:
- correct file label
- minimal allow rule in appropriate `.te`

Avoid:
- permissive mode
- broad `allow * *:* *`

## 5. Smali/framework patching

Use when overlay/prop cannot fix behavior.

Workflow:
1. locate class/method from stack trace or string
2. decompile minimal target (apk/jar)
3. patch smallest logic
4. recompile
5. verify bytecode references/resources
6. record exact class/method and reason

Examples of valid targets:
- SystemUI refresh-rate/animation policy gate
- SmsPermissions default-SMS gate (when proven root cause)
- keyguard PIN length logic
- settings visibility gate

Never patch without a captured failure.

## 6. Permissions

### App permissions
Grant only when needed for testing; shipped fix should be manifest/role/policy correct.

### Priv-app permissions
Place XML in the correct priv-app permissions dir matching partition.

### Role holders
For SMS/call assistants, validate role:
```sh
cmd role get-role-holders android.app.role.SMS
```

## 7. Audio

Check:
- `audio_policy_configuration.xml`
- mixer paths
- usecase routes for speaker/mic/voice call
- volume steps

Evidence:
```sh
dumpsys media.audio_policy
dumpsys audio
```
Real test: speaker, mic recording, voice call earpiece/speaker path.

## 8. Display / refresh rate

Check:
- `persist` display props
- settings keys (`peak_refresh_rate`, `min_refresh_rate`, OEM keys)
- overlay/device config
- surfaceflinger

Evidence:
```sh
dumpsys display | grep -i -E "mBaseDisplayInfo|refresh|mode|fps"
settings list secure | grep refresh
settings list system | grep refresh
```
Real test: settings toggle survives reboot; UI feels 120 Hz; no stuck 60 after unlock.

## 9. SMS / telephony (ruan)

For SMS failure, inspect in order:
1. default SMS app role
2. runtime permissions
3. `SmsApplication` default resolution
4. `SmsPermissions` caller checks
5. provider write/persist errors
6. IMS vs CS SMS path (`ImsSmsDispatcher` logs)
7. OEM security/permission interceptors

Evidence:
```sh
logcat -b all | grep -E "SmsPermissions|SmsDispatchersController|SEND_SMS|SMS_SENT|SmsProvider|ImsSmsDispatcher"
```

Do not claim fixed until real send/receive passes.

## 10. Wi-Fi / storage / media

`/sdcard` missing:
- check `vold`, `sm list-volumes`
- ensure `/data/media/0` label is `media_rw_data_file`
- let vold create/populate

Wi-Fi dead:
- check firmware mount, `wlan` driver, MAC address, supplicant logs.

## 11. Remove dead OEM features

If a feature depends on missing APK/service:
- remove its config entry, widget provider, or settings shortcut
- or ship the required dependency

Dead entries create "quiet" UI but noisy logs and broken UX.

## 12. Change record format

For every patch:
```text
id: P-001
symptom:
evidence:
root cause:
files changed:
risk:
validation row:
result:
```
