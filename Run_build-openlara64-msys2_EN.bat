@echo off
chcp 65001 > nul
title OpenLara 64 (aka Tomb Raider 64) N64 ROM Builder

echo ==================================================================
echo   Launching MSYS2 UCRT64 environment to build OpenLara64...
echo ==================================================================
echo.

rem Starts the MSYS2/UCRT64 terminal and executes build-openlara64-msys2_EN.sh in the current directory
C:\msys64\msys2_shell.cmd -ucrt64 -where "%~dp0" -c "./build-openlara64-msys2_EN.sh"

echo.
echo ==================================================================
echo   The build process has been handed over to MSYS2.
echo   This window will now close. Explorer windows will
echo   open automatically once the build is complete!
echo ==================================================================
pause