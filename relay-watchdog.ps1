# Runs the Windows-native proxy relay and self-restarts it if it ever exits.
# No WSL dependency - runs proxy_relay.ps1 directly.

$relayScript = "C:\Users\xiaxuanc\AppData\Local\TypelessProxyRelay\proxy_relay.ps1"

while ($true) {
    Start-Process powershell.exe `
        -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$relayScript`"" `
        -WindowStyle Hidden -Wait
    Start-Sleep -Seconds 5
}
