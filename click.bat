@echo off
REM ============================================================
REM  Typeless Proxy Relay - double-click launcher
REM  Self-elevates (port 443 needs admin), then starts the relay
REM  hidden via proxy_relay.ps1 in this folder.
REM ============================================================

REM --- Re-launch elevated if not already admin ---
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo Requesting administrator privileges...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

set "SCRIPT=%~dp0proxy_relay.ps1"

echo Starting Typeless proxy relay...
echo   Script: %SCRIPT%

REM --- Launch the relay hidden ---
powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%SCRIPT%"

REM (proxy_relay.ps1 runs forever; if it returns, the port was likely in use)
echo Relay process exited. Port 443 may already be in use.
timeout /t 5 >nul
