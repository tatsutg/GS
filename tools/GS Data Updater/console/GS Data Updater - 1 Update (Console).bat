@echo off
rem Step 1 after a game update (GL and JP).
rem Decrypts the new master DBs to dlc\<Region>\_DATABASE, then copies new/changed
rem game files from "<drive>:\game data\GL|JP GRAND SUMMONERS" into the repo,
rem then decrypts the game Lua (boss mechanics, unit kits) to dlc\<Region>\additional_lua.
rem Lua key: GS_LUA_KEY, else tools\lua_key.txt (one line, never committed).
rem Afterwards: commit + push. GitHub rebuilds Global by itself.
setlocal
cd /d "%~dp0..\..\.."
set PYTHONUTF8=1
set PYTHONIOENCODING=utf-8

echo ===== Decrypt databases (GL + JP) =====
python tools\decrypt_db.py || goto fail
echo.
echo ===== Sync game files (GL + JP) =====
python tools\sync_dlc.py || goto fail
echo.
echo ===== Decrypt Lua (GL + JP) =====
if not defined GS_LUA_KEY if exist tools\lua_key.txt set /p GS_LUA_KEY=<tools\lua_key.txt
if defined GS_LUA_KEY (
    python tools\decrypt_lua.py Global Japan || goto fail
) else (
    echo SKIPPED: no Lua key. Put it in tools\lua_key.txt ^(one line^), then run this again.
)
echo.
echo DONE. Check the lists above, then commit + push.
echo For JP English, run "GS Data Updater - 2 Build JP + English (Console).bat" next.
pause
exit /b 0

:fail
echo.
echo FAILED - see the error above. Nothing after it was run.
pause
exit /b 1
