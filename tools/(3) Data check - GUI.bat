@echo off
rem GS Data Check: what the website is still missing per unit / equip (read-only window).
rem Light / dark follows the Windows app theme.
where pythonw >nul 2>nul || (echo Python not found. & pause & exit /b 1)
start "" pythonw "%~dp0data_check.pyw"
