@echo off
rem Rebuilds "GS Data Check.exe" from launcher.cs + app.ico (C# compiler that ships with Windows).
"%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /win32icon:"%~dp0app.ico" /out:"%~dp0GS Data Check.exe" "%~dp0launcher.cs"
