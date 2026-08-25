#requires -RunAsAdministrator
# ============================================================
#  Migrate Typeless Proxy Relay: WSL/Python  ->  Windows-native
#  - Stops & removes the old WSL auto-start (scheduled task + watchdog)
#  - Kills the running WSL python3 relay (frees port 443)
#  - Installs the native proxy_relay.ps1 + relay-watchdog.ps1
#  - Re-registers the scheduled task to run the native relay
#  - Starts it and verifies :443 is listening on the Windows host
# ============================================================

$ErrorActionPreference = "Stop"
$taskName = "TypelessProxyRelay"
$repoDir  = $PSScriptRoot
$installDir = Join-Path $env:LOCALAPPDATA "TypelessProxyRelay"

Write-Host "== Typeless relay migration: WSL -> Windows-native ==" -ForegroundColor Cyan
Write-Host "Repo:    $repoDir"
Write-Host "Install: $installDir`n"

# --- 1. Stop the existing scheduled task (was launching the WSL watchdog) ---
Write-Host "[1/6] Stopping scheduled task '$taskName'..."
Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue

# --- 2. Kill the running WSL python relay (frees port 443) ---
Write-Host "[2/6] Killing WSL python3 relay in Ubuntu (if running)..."
& "$env:WinDir\System32\wsl.exe" -d Ubuntu -u root -- pkill -f proxy_relay.py 2>$null
Start-Sleep -Seconds 2

# --- 3. Install native files into LOCALAPPDATA ---
Write-Host "[3/6] Installing native files to $installDir..."
New-Item -ItemType Directory -Force -Path $installDir | Out-Null
Copy-Item (Join-Path $repoDir "proxy_relay.ps1")    (Join-Path $installDir "proxy_relay.ps1")    -Force
Copy-Item (Join-Path $repoDir "relay-watchdog.ps1") (Join-Path $installDir "relay-watchdog.ps1") -Force
# Remove the stale WSL python relay so nothing accidentally launches it again.
Remove-Item (Join-Path $installDir "proxy_relay.py") -Force -ErrorAction SilentlyContinue
Write-Host "      Installed: proxy_relay.ps1, relay-watchdog.ps1 (removed old proxy_relay.py)"

# --- 4. Re-register the scheduled task to run the native watchdog ---
Write-Host "[4/6] Re-registering scheduled task (native, RunLevel Highest)..."
$watchdogPath = Join-Path $installDir "relay-watchdog.ps1"
$action = New-ScheduledTaskAction -Execute "powershell.exe" `
    -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$watchdogPath`""
$trigger       = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
$trigger.Delay = "PT20S"
$settings = New-ScheduledTaskSettingsSet `
    -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -StartWhenAvailable -ExecutionTimeLimit ([TimeSpan]::Zero) -Hidden
$principal = New-ScheduledTaskPrincipal `
    -UserId "$env:USERDOMAIN\$env:USERNAME" -RunLevel Highest
Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger `
    -Settings $settings -Principal $principal `
    -Description "Windows-native TCP relay for Typeless traffic via corporate proxy. No WSL dependency." | Out-Null

# --- 5. Start it now ---
Write-Host "[5/6] Starting the native relay..."
Start-ScheduledTask -TaskName $taskName
Start-Sleep -Seconds 6

# --- 6. Verify :443 is listening on the Windows host ---
Write-Host "[6/6] Verifying port 443 on the Windows host..."
$listening = Get-NetTCPConnection -LocalPort 443 -State Listen -ErrorAction SilentlyContinue |
             Where-Object { $_.LocalAddress -in @("0.0.0.0", "::") }
if ($listening) {
    Write-Host "`n[OK] Native relay is listening on :443. WSL auto-start removed." -ForegroundColor Green
    $listening | Format-Table LocalAddress, LocalPort, State, OwningProcess -AutoSize
} else {
    Write-Host "`n[WARN] Nothing listening on :443 yet. Check with:" -ForegroundColor Yellow
    Write-Host '  Get-NetTCPConnection -LocalPort 443 -State Listen'
    Write-Host '  Get-ScheduledTask -TaskName TypelessProxyRelay | Select State'
}

Write-Host "`nDone. Press any key to close..."
$null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
