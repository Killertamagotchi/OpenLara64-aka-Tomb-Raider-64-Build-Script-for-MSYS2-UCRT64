@echo off
chcp 65001 > nul
title OpenLara 64 (aka. Tomb Raider 64) N64 ROM Builder

echo ==================================================================
echo   Starte MSYS2 UCRT64-Umgebung für Build OpenLara64...
echo ==================================================================
echo.

rem Startet das MSYS2/UCRT64-Terminal und führt die build-openlara64-msys2_DE.sh im aktuellen Verzeichnis aus
C:\msys64\msys2_shell.cmd -ucrt64 -where "%~dp0" -c "./build-openlara64-msys2_DE.sh"

echo.
echo ==================================================================
echo   Der Build-Prozess wurde an MSYS2 übergeben.
echo   Dieses Fenster schliesst sich jetzt. Die Explorer-Fenster 
echo   öffnen sich automatisch, sobald der Build fertig ist!
echo ==================================================================
pause