@echo off
chcp 65001 > nul
title MSYS2 UCRT64 Script Runner (%~n0)

rem Sucht automatisch nach der .sh-Datei mit dem gleichen Namen wie diese .bat-Datei
set "SCRIPT_NAME=%~n0.sh"

echo ==================================================================
echo   Starte MSYS2 UCRT64-Umgebung für: %SCRIPT_NAME%
echo ==================================================================
echo.

C:\msys64\msys2_shell.cmd -ucrt64 -defterm -no-start -where "%~dp0" -c "bash -i -l -c './%SCRIPT_NAME%'; echo ''; read -p 'Drücke ENTER zum Schließen...'"
