$taskName    = "TypelessProxyRelay"
$watchdogPath = "C:\Users\xiaxuanc\AppData\Local\TypelessProxyRelay\relay-watchdog.ps1"

$action = New-ScheduledTaskAction -Execute "powershell.exe" `
    -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$watchdogPath`""

$trigger       = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
$trigger.Delay = "PT20S"

$settings = New-ScheduledTaskSettingsSet `
    -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -StartWhenAvailable -ExecutionTimeLimit ([TimeSpan]::Zero) -Hidden

# RunLevel Highest required to bind port 443 on Windows
$principal = New-ScheduledTaskPrincipal `
    -UserId "$env:USERDOMAIN\$env:USERNAME" -RunLevel Highest

Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue

Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger `
    -Settings $settings -Principal $principal `
    -Description "Windows-native TCP relay for Typeless traffic via corporate proxy. No WSL dependency." | Out-Null

Write-Host "Registered scheduled task '$taskName'."
Get-ScheduledTask -TaskName $taskName | Select-Object TaskName, State
