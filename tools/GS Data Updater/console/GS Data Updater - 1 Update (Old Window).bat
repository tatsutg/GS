@echo off
rem Window version of "GS Data Updater - 1 Update (Console).bat": same steps, step table + progress bar.
rem Light / dark follows the Windows app theme.
where pythonw >nul 2>nul || (echo Python not found. & pause & exit /b 1)
start "" pythonw "%~dp0steps_gui.pyw" update
