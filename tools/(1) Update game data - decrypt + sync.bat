@echo off
rem Step 1 after a game update (GL and JP).
rem Decrypts the new master DBs to dlc\<Region>\_DATABASE, then copies new/changed
rem game files from "<drive>:\game data\GL|JP GRAND SUMMONERS" into the repo.
rem Afterwards: commit + push. GitHub rebuilds Global by itself.
setlocal
cd /d "%~dp0.."
set PYTHONUTF8=1
set PYTHONIOENCODING=utf-8

echo ===== Decrypt databases (GL + JP) =====
python tools\decrypt_db.py || goto fail
echo.
echo ===== Sync game files (GL + JP) =====
python tools\sync_dlc.py || goto fail
echo.
echo DONE. Check the lists above, then commit + push.
echo For JP English, run "(2) Build JP data + English.bat" next.
pause
exit /b 0

:fail
echo.
echo FAILED - see the error above. Nothing after it was run.
pause
exit /b 1
