@echo off
setlocal EnableExtensions
cd /d "%~dp0"

rem World Funky - Windows release builder
rem Requires Haxe, Neko, Lime/OpenFL and MSVC (Visual Studio Build Tools).

if exist "C:\HaxeToolkit\haxe" set "PATH=C:\HaxeToolkit\haxe;C:\HaxeToolkit\neko;%PATH%"

echo ============================================
echo  World Funky - Windows release build
echo ============================================
echo.

rem Stop the game so the linker can replace WorldFunky.exe.
taskkill /IM WorldFunky.exe /F >nul 2>nul

rem Interrupted HXCPP builds can leave zero-byte object files behind.
if exist "export\release\windows\obj" (
    for %%F in ("export\release\windows\obj\*.obj") do if %%~zF==0 del "%%F" >nul 2>nul
)

haxelib run lime build windows -release
if errorlevel 1 goto :failed

if not exist "export\release\windows\bin\WorldFunky.exe" goto :failed

echo.
echo Build created:
echo   %CD%\export\release\windows\bin\WorldFunky.exe
echo.
echo Optional single-file package:
echo   powershell -NoProfile -ExecutionPolicy Bypass -File packaging\windows_single\make_single_exe.ps1
echo.
exit /b 0

:failed
echo.
echo Windows build failed. Make sure Haxe, Neko, Lime and MSVC are installed.
exit /b 1
