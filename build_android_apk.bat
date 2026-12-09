@echo off
setlocal EnableExtensions
cd /d "%~dp0"

rem World Funky - Android APK builder
rem Requires Haxe, Neko, Lime/OpenFL and the Android SDK configured for Lime.

if exist "C:\HaxeToolkit\haxe" set "PATH=C:\HaxeToolkit\haxe;C:\HaxeToolkit\neko;%PATH%"

echo ============================================
echo  World Funky - Android release build
echo ============================================
echo.

haxelib run lime build android -release
if errorlevel 1 goto :failed

set "APK="
if exist "export\release\android\bin\app\build\outputs\apk\release\app-release.apk" set "APK=export\release\android\bin\app\build\outputs\apk\release\app-release.apk"
if not defined APK if exist "export\release\android\bin\app\build\outputs\apk\release\app-release-unsigned.apk" set "APK=export\release\android\bin\app\build\outputs\apk\release\app-release-unsigned.apk"
if not defined APK if exist "export\release\android\bin\WorldFunky.apk" set "APK=export\release\android\bin\WorldFunky.apk"

if defined APK (
    echo.
    echo APK created:
    echo   %CD%\%APK%
    echo.
) else (
    echo.
    echo Build finished. Check export\release\android\bin for the APK.
    echo.
)

exit /b 0

:failed
echo.
echo Android build failed. Make sure the Android SDK and NDK are installed
echo and that `lime setup android` has been run.
exit /b 1
