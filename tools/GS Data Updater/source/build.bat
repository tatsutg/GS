@echo off
rem Builds the app into a folder (default: the folder above this one), with its own copy of .NET and Python, so it runs on any 64-bit Windows 10/11 PC.
rem Result: "GS Data Updater.exe" and the "app" folder (dlls + .NET + Python). Close the app first.
rem Needs the .NET 10 SDK and Python 3.11 with "cryptography" on this PC only. usage: build.bat [output folder]
setlocal
set "OUT=%~1"
if "%OUT%"=="" for %%i in ("%~dp0..") do set "OUT=%%~fi"
set "NET=%ProgramFiles%\dotnet"
set "TMPART=%TEMP%\gs-data-updater-build"
set "BUILT=GSDataUpdater.exe"
set "EXE=GS Data Updater.exe"
if exist "%TMPART%\out" rmdir /s /q "%TMPART%\out"
rem Published to temp first: .NET ignores source files that are inside the output folder.
dotnet publish "%~dp0App" -c Release -o "%TMPART%\out" --artifacts-path "%TMPART%" -v q -nologo || exit /b 1
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0set-exe-folder.ps1" "%TMPART%\out\%BUILT%" "%TMPART%\%EXE%" || exit /b 1
robocopy "%TMPART%\out" "%OUT%\app" /xf "%BUILT%" /r:1 /w:1 /njh /njs /ndl /nfl /np >nul
if errorlevel 8 (echo Could not copy the app. Is it still open? & exit /b 1)
copy /y "%TMPART%\%EXE%" "%OUT%\" >nul || exit /b 1
set "VER="
for /f "delims=" %%v in ('dir /b /ad /on "%NET%\shared\Microsoft.WindowsDesktop.App\10.*"') do set "VER=%%v"
if "%VER%"=="" (echo .NET 10 desktop runtime not found. & exit /b 1)
if exist "%OUT%\app\runtime\shared\Microsoft.WindowsDesktop.App\%VER%" goto done
for %%d in (host\fxr shared\Microsoft.NETCore.App shared\Microsoft.WindowsDesktop.App) do (
  robocopy "%NET%\%%d\%VER%" "%OUT%\app\runtime\%%d\%VER%" /e /r:1 /w:1 /njh /njs /ndl /nfl /np >nul
  if errorlevel 8 (echo Could not copy the .NET runtime. & exit /b 1)
)
copy /y "%NET%\LICENSE.txt" "%OUT%\app\runtime\" >nul
copy /y "%NET%\ThirdPartyNotices.txt" "%OUT%\app\runtime\" >nul
:done
rem Python for the repo's scripts: standard library + cryptography
if exist "%OUT%\app\python\python.exe" goto ready
set "PY="
for /f "delims=" %%p in ('py -3.11 -c "import sys,cryptography;print(sys.base_prefix)"') do set "PY=%%p"
if "%PY%"=="" (echo Python 3.11 with cryptography not found. & exit /b 1)
for %%f in (python.exe python3.dll python311.dll vcruntime140.dll vcruntime140_1.dll LICENSE.txt) do (
  if not exist "%OUT%\app\python" mkdir "%OUT%\app\python"
  copy /y "%PY%\%%f" "%OUT%\app\python\" >nul || exit /b 1
)
robocopy "%PY%\DLLs" "%OUT%\app\python\DLLs" *.pyd *.dll /xf _test*.pyd _tkinter.pyd tcl*.dll tk*.dll /r:1 /w:1 /njh /njs /ndl /nfl /np >nul
if errorlevel 8 exit /b 1
robocopy "%PY%\Lib" "%OUT%\app\python\Lib" /e /xd __pycache__ site-packages test tests idlelib tkinter turtledemo ensurepip lib2to3 /r:1 /w:1 /njh /njs /ndl /nfl /np >nul
if errorlevel 8 exit /b 1
for /d %%d in ("%PY%\Lib\site-packages\cryptography*" "%PY%\Lib\site-packages\cffi*") do (
  robocopy "%%d" "%OUT%\app\python\Lib\site-packages\%%~nxd" /e /xd __pycache__ /r:1 /w:1 /njh /njs /ndl /nfl /np >nul
  if errorlevel 8 exit /b 1
)
copy /y "%PY%\Lib\site-packages\_cffi_backend.cp311-win_amd64.pyd" "%OUT%\app\python\Lib\site-packages\" >nul || exit /b 1
"%OUT%\app\python\python.exe" -s -c "from cryptography.hazmat.primitives.ciphers import Cipher; import sqlite3" || exit /b 1
:ready
echo Built: %OUT%
exit /b 0
