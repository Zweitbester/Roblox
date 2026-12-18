@echo off
rem Richtet die Roblox-Werkzeuge ein (Rokit, Rojo, StyLua, Selene).
rem Doppelklick genuegt. Optional: install_tools.cmd -WithPython
rem Startet das PowerShell-Skript fuer genau diesen Aufruf mit -ExecutionPolicy Bypass.
echo Roblox-Werkzeuge werden eingerichtet ...
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\setup\install_tools.ps1" %*
set "SETUP_EXITCODE=%ERRORLEVEL%"
echo.
echo Fertig (Exitcode %SETUP_EXITCODE%). Zum Schliessen eine Taste druecken.
pause >nul
exit /b %SETUP_EXITCODE%
