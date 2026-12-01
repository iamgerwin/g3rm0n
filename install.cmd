@echo off
rem Install g3rm0n on Windows 10 or 11 from Command Prompt: runs install.ps1, which is beside
rem this file. Options are passed on, e.g. install.cmd -Version 0.1.8 or install.cmd -Uninstall.
rem (-ExecutionPolicy Bypass applies to this one run; your policy is not changed.)
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" %*
exit /b %ERRORLEVEL%
