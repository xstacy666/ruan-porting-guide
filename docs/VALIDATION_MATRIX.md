# Validation Matrix

Every row must be PASS with evidence before the port is "quiet, bootable, fixed".

Evidence file names:
- `logs/boot.log`
- `logs/logcat_all.txt`
- `logs/idle-5min.log`
- `logs/getprop.txt`
- `logs/dumpsys_*.txt`
- `logs/settings_*.txt`
- `screenshots/`
- `logs/flash_log.txt`

Result values: PASS / FAIL / BLOCKED.

## A. Build and flash

| ID | Guarantee | Command/action | Expected | Evidence |
|---|---|---|---|---|
| B01 | Inputs hashed | `sha256sum` all inputs | hashes recorded | `logs/input.sha256` |
| B02 | Raw super size correct | `simg2img super.img super.raw.img; stat -c '%s'` | `9126805504` | `logs/super-size.txt` |
| B03 | Partition map sane | `lpdump super.img` | all expected logical partitions | `logs/out-super.lpdump.txt` |
| B04 | EROFS clean | `fsck.erofs out/*.img` | no errors | `logs/fsck-erofs.txt` |
| B05 | Flash script has no wipe | `grep -n -- "-w\|erase\|format" flash_plan.*` | no destructive wipe | script review |
| B06 | Flash completed | human flash | no fatal flash errors | `logs/flash_log.txt` |
| B07 | Correct vbmeta flashed | `fastboot getvar all` | expected state | `logs/flash_getvar.txt` |

## B. Boot

| ID | Guarantee | Command | Expected | Evidence |
|---|---|---|---|---|
| S01 | Boot completes | `getprop sys.boot_completed` | `1` | `logs/boot.log` |
| S02 | Cold boot twice | reboot and repeat S01 | PASS twice | `logs/boot2.log` |
| S03 | No SystemServer loop | `grep 'FATAL EXCEPTION\|SystemServer.*restart' idle-5min.log` | no crash loop | `logs/idle-5min.log` |
| S04 | SELinux enforcing | `getenforce` | `Enforcing` | `logs/selinux.txt` |
| S05 | No AVC storm | count repeated `avc: denied` | no unexplained repeat | `logs/idle-5min.log` |
| S06 | No tombstone loop | grep `tombstone\|crash` | no loop | `logs/logcat_all.txt` |

## C. Storage

| ID | Guarantee | Command | Expected |
|---|---|---|---|
| D01 | `/data` rw | `mount \| grep ' /data '` | rw |
| D02 | `/sdcard` writable | touch/rm test file | success |
| D03 | vold stable | logcat grep `vold\|StorageManager` | no mount loop |
| D04 | Media label | `ls -Z /data/media/0` | `media_rw_data_file` where applicable |

## D. Display

| ID | Guarantee | Command | Expected |
|---|---|---|---|
| DIS1 | Panel on | screenshot | visible UI |
| DIS2 | Density sane | `wm density` | device expected |
| DIS3 | Refresh active | `dumpsys display` grep refresh | target mode active |
| DIS4 | Refresh persistent | reboot + repeat DIS3 | same mode |
| DIS5 | No corner double-rounding | screenshot | matches panel |
| DIS6 | No OTI lock after sleep | screen off/on + DIS3 | target mode active |

## E. UI / SystemUI / launcher

| ID | Guarantee | Command | Expected |
|---|---|---|---|
| U1 | SystemUI alive | `pidof com.android.systemui` | non-empty |
| U2 | Notification shade | tap/swipe | opens |
| U3 | Quick settings | tap | opens |
| U4 | Launcher grid | screenshot / `dumpsys` | no overlap |
| U5 | App drawer | open | items readable |
| U6 | Lockscreen PIN | set 4 and 6 digit PINs | correct dot count + unlock |

## F. Network

| ID | Guarantee | Command | Expected |
|---|---|---|---|
| N1 | Wi-Fi on | settings toggle | enabled |
| N2 | Wi-Fi scan | dumpsys wifi | networks listed |
| N3 | Wi-Fi connect | connect AP | connected |
| N4 | Wi-Fi after reboot | reboot + N3 | connected |
| N5 | Bluetooth on | settings toggle | enabled |
| N6 | BT pair/audio | pair device | connected |
| N7 | Hotspot | enable | clients can connect |

## G. Audio

| ID | Guarantee | Action | Expected |
|---|---|---|---|
| A1 | Speaker media | play audio | audible |
| A2 | Mic record | recorder app | captures voice |
| A3 | Call speaker | voice call | audible |
| A4 | Call mic | voice call | other side hears |
| A5 | BT audio | connect headset | audible |

## H. Camera

| ID | Guarantee | Action | Expected |
|---|---|---|---|
| C1 | Rear camera | open app | preview |
| C2 | Front camera | switch | preview |
| C3 | Photo | capture | saved |
| C4 | Video | record | saved |
| C5 | Torch | toggle | light on/off |

## I. Cellular (ruan only)

| ID | Guarantee | Command/action | Expected |
|---|---|---|---|
| R1 | SIM detected | `getprop gsm.sim.state` | READY/LOADED |
| R2 | Registration | `dumpsys telephony.registry` | IN_SERVICE |
| R3 | Mobile data | disable Wi-Fi browse | data works |
| R4 | Outgoing call | place call | connects |
| R5 | Incoming call | receive call | rings |
| R6 | SMS role | `cmd role get-role-holders android.app.role.SMS` | default app |
| R7 | SMS send | send real SMS + logcat | no permission/persist failure |
| R8 | SMS receive | receive SMS | appears in app |
| R9 | IMS/CS path | logcat grep dispatcher | no silent failure |

`dizi`: mark cellular rows BLOCKED by design; verify no RIL retry loop.

## J. Sensors / power

| ID | Guarantee | Action | Expected |
|---|---|---|---|
| P1 | Rotation | rotate tablet | UI rotates |
| P2 | Battery % | settings | sane value |
| P3 | Charging | plug charger | charging state |
| P4 | Sleep/wake | screen off/on | normal |

## K. OEM features

| ID | Guarantee | Action | Expected |
|---|---|---|---|
| O1 | Assistant/widget | open feature | works or disabled cleanly |
| O2 | Theme/fonts | change | applies |
| O3 | Privacy/password | open | not greyed / fallback documented |
| O4 | Gestures | DT2W/DT2S | works as configured |

## L. Quietness

| ID | Guarantee | Command | Expected |
|---|---|---|---|
| Q1 | No boot crash | idle-5min grep FATAL | none |
| Q2 | No ANR | idle-5min grep ANR | none |
| Q3 | No watchdog | idle-5min grep Watchdog | none |
| Q4 | No repeating AVC | count | only allowlisted |
| Q5 | No RIL loop (dizi) | grep RIL retries | bounded/absent |
| Q6 | No SMS permission error | grep SmsPermissions | no false gate |

## Result summary

```text
Build:   __/__
Boot:    __/__
Storage: __/__
Display: __/__
UI:      __/__
Network: __/__
Audio:   __/__
Camera:  __/__
Cell:    __/__ (or BLOCKED for dizi)
Power:   __/__
OEM:     __/__
Quiet:   __/__
Overall: READY / NOT READY
```
