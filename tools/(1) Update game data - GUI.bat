@echo off
rem Window version of "(1) Update game data - decrypt + sync.bat": same steps, step table + progress bar.
rem Light / dark follows the Windows app theme.
where pythonw >nul 2>nul || (echo Python not found. & pause & exit /b 1)
start "" pythonw "%~dp0update_game_data_gui.pyw"
