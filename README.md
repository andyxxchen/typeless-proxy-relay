# Typeless Proxy Relay (Windows Native)

A lightweight TCP relay that tunnels [Typeless](https://typeless.com) traffic through the corporate forward proxy (`proxy-dmz.intel.com`) to `api.typeless.com:443`, using an HTTP CONNECT handshake. TLS is **not** terminated — it is relayed byte-for-byte so the client↔server TLS session stays intact.

This is a **Windows-native replacement** for the original WSL-based setup. No WSL, no Python, no extra dependencies — just PowerShell + .NET (built into Windows).

## Files

| File | Purpose |
|---|---|
| `proxy_relay.ps1` | Main relay — listens on `:443`, tunnels via corporate proxy |
| `relay-watchdog.ps1` | Watchdog loop — restarts the relay if it ever exits |
| `register-task.ps1` | Registers a Task Scheduler entry to auto-start the watchdog at login |

## Setup (one-time)

> Requires an **elevated (admin) PowerShell** — the relay binds port 443 which needs admin on Windows.

**1. Register the scheduled task (auto-start at login):**

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\register-task.ps1
```

**2. Start the relay immediately (no need to log out/in):**

```powershell
Start-Process powershell.exe `
  -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PWD\proxy_relay.ps1`"" `
  -Verb RunAs
```

**3. Verify it's running:**

```powershell
netstat -ano | findstr "0.0.0.0:443.*LISTEN"
```

## How it works

```
Typeless app
    │  TLS to api.typeless.com
    ▼
localhost:443  (proxy_relay.ps1)
    │  HTTP CONNECT api.typeless.com:443
    ▼
proxy-dmz.intel.com:912  (corporate forward proxy)
    │  tunnels raw bytes
    ▼
api.typeless.com:443
```

The relay accepts a TCP connection, opens a connection to the corporate proxy, sends an HTTP CONNECT request, checks for `200 Connection Established`, then bidirectionally forwards raw bytes on two background threads.

## Uninstall

```powershell
# Stop and remove the scheduled task (admin PowerShell)
Stop-ScheduledTask -TaskName TypelessProxyRelay
Unregister-ScheduledTask -TaskName TypelessProxyRelay -Confirm:$false

# Kill any running relay process
Get-Process -Name powershell | Where-Object { $_.MainWindowTitle -eq "" } | Stop-Process
```

## Configuration

Edit the params at the top of `proxy_relay.ps1`:

```powershell
param(
    [string]$ListenHost = "0.0.0.0",
    [int]   $ListenPort = 443,
    [string]$ProxyHost  = "proxy-dmz.intel.com",
    [int]   $ProxyPort  = 912,
    [string]$TargetHost = "api.typeless.com",
    [int]   $TargetPort = 443
)
```
