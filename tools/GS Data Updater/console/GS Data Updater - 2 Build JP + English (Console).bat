@echo off
rem Step 2, after "GS Data Updater - 1 Update". Builds Global units/equips (needed by the JP steps),
rem the JP server data by hand (GitHub only auto-builds Global), then the JP English overlay.
rem Global's official names replace hand names once Global has the unit/equip.
rem Afterwards: commit + push.
setlocal
cd /d "%~dp0..\..\.."
set PYTHONUTF8=1
set PYTHONIOENCODING=utf-8
rem Global first: the JP English names and the JP-only list (dlc\v2_servers.json) read the
rem Global build. GitHub rebuilds Global after the push, but that is too late for the steps below.
echo ===== Global units =====
python tools\build_unitsv2_detail.py || goto fail
echo ===== Global equips =====
python tools\build_equipsv2_detail.py || goto fail

set GS_REGION=Japan
echo ===== JP units =====
python tools\build_unitsv2_detail.py || goto fail
echo ===== JP equips =====
python tools\build_equipsv2_detail.py || goto fail
echo ===== JP summons =====
python tools\build_summons_detail.py || goto fail
echo ===== JP quests =====
python tools\build_quests_detail.py || goto fail
set GS_REGION=
echo.
echo ===== JP English: units =====
python tools\build_unitsv2_en.py || goto fail
echo ===== JP English: equips =====
python tools\build_equipsv2_en.py || goto fail
echo.
echo DONE. Lines still in Japanese: run these to list them
echo    python tools\build_unitsv2_en.py --miss
echo    python tools\build_equipsv2_en.py --miss
echo Then commit + push.
pause
exit /b 0

:fail
echo.
echo FAILED - see the error above. Nothing after it was run.
pause
exit /b 1
