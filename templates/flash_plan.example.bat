@echo off
setlocal EnableExtensions
cd /d "%~dp0"

rem HUMAN-REVIEWED TEMPLATE. Do not run blindly.
rem - Verify SHA256SUMS first.
rem - Never add fastboot -w.
rem - Dirty flash by default. Clean flash requires manual F2FS userdata format.

set "FB=fastboot"

echo Checking device...
%FB% devices
%FB% getvar is-userspace

echo.
echo Verify SHA256SUMS before continuing.
pause

echo Flashing boot chain...
%FB% flash boot_a boot.img || goto :err
%FB% flash boot_b boot.img || goto :err
%FB% flash vendor_boot_a vendor_boot.img || goto :err
%FB% flash vendor_boot_b vendor_boot.img || goto :err
%FB% flash dtbo_a dtbo.img || goto :err
%FB% flash dtbo_b dtbo.img || goto :err

echo Flashing vbmeta...
%FB% flash vbmeta_a vbmeta.img || goto :err
%FB% flash vbmeta_b vbmeta.img || goto :err
%FB% flash vbmeta_system_a vbmeta_system.img || goto :err
%FB% flash vbmeta_system_b vbmeta_system.img || goto :err

echo Setting active slot A...
%FB% --set-active=a || %FB% set_active a || goto :err

echo Flashing super (if this fails, reboot to fastbootd and retry super only)...
%FB% flash super super.img || goto :super_fail

echo Rebooting...
%FB% reboot
echo Done.
exit /b 0

:super_fail
echo.
echo super flash failed. Reboot to fastbootd, then run:
echo   fastboot flash super super.img
echo   fastboot reboot
exit /b 1

:err
echo.
echo Flash step failed. Do NOT wipe userdata. Save logs and diagnose.
exit /b 1
