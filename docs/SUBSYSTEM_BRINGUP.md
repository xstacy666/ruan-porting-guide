# Subsystem Bring-Up

Bring up in dependency order. A higher layer cannot be trusted until lower layers pass.

## Order

1. Boot chain / mount / encryption
2. Core Android services
3. Storage / media
4. Display / touch / input
5. Launcher / lockscreen / settings
6. Network (Wi-Fi/BT)
7. Audio
8. Camera
9. Cellular / calls / SMS (ruan)
10. Sensors / battery / charging
11. OEM features

## PASS criteria

### 1. Boot
PASS when:
- `getprop sys.boot_completed` returns `1`
- no repeated `zygote`/`system_server` restarts
- no boot animation loop after reasonable wait

Evidence:
```sh
adb wait-for-device
adb shell getprop sys.boot_completed
adb logcat -b all -d | grep -E "FATAL EXCEPTION|AndroidRuntime|fatal|Watchdog"
```

### 2. Storage
PASS when:
- `/data` mounted rw
- `/sdcard` exists and is writable
- Downloads/screenshots visible

Evidence:
```sh
adb shell mount | grep ' /data '
adb shell ls /sdcard/
adb shell touch /sdcard/.port_test && adb shell rm /sdcard/.port_test
```

### 3. Display
PASS when:
- panel on, no black screen
- correct density/layout
- target refresh rate active and persists after reboot

Evidence:
```sh
adb shell dumpsys display | grep -i -E 'DisplayModeRecord|mBaseDisplayInfo|refreshRate'
adb shell settings get system peak_refresh_rate
```

### 4. Touch / gestures
PASS when:
- touch works across screen
- DT2W/DT2S/gestures behave as configured

### 5. Launcher / UI
PASS when:
- launcher renders without overlap
- no SystemUI crash loop
- quick settings opens
- notifications shade usable

### 6. Wi-Fi
PASS when:
- Wi-Fi turns on
- scans networks
- connects
- survives reboot

Evidence:
```sh
adb shell dumpsys wifi | grep -i -E 'Wi-Fi is|mWifiInfo|state'
adb shell ip addr show wlan0
```

### 7. Bluetooth
PASS when:
- enables
- scans/pairs
- audio device connects if available

### 8. Audio
PASS when:
- speaker plays media
- mic records
- voice call audio routes correctly (ruan)

### 9. Camera
PASS when:
- front/rear open
- photo/video capture works
- torch works

### 10. Cellular (ruan only)
PASS when:
- SIM detected
- mobile data works
- incoming/outgoing voice call works
- SMS send/receive works

Evidence:
```sh
adb shell getprop gsm.sim.state
adb shell dumpsys telephony.registry | grep -i -E 'mServiceState|mSignalStrength'
adb logcat -b all -d | grep -E 'SmsPermissions|SEND_SMS|SMS_SENT'
```

### 11. Sensors / battery
PASS when:
- auto-rotation works
- battery percentage sane
- charging detected

### 12. Quiet log check

After boot complete, capture 5 minutes idle:

```sh
adb logcat -b all -v threadtime > logs/idle-5min.log
```

Flag as NOT quiet if you see repeating:
- `FATAL EXCEPTION`
- `ANR in`
- `Watchdog`
- tombstone/crash loops
- SELinux AVC storms for same denial
- RIL/telephony retry loops
- `vold` mount loops
- `StorageManagerService` volume loops

Benign warnings must be allowlisted in evidence report.
