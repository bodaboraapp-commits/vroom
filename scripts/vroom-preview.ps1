# Vroom preview watchdog
# Ensures the Phoenix dev server (port 4000) and the permanent named Cloudflare
# tunnel (vroom.komiuta.com, metrics 127.0.0.1:20248) are running.
# Safe to run repeatedly: it only starts things that are missing.

$ErrorActionPreference = 'SilentlyContinue'
$root = 'C:\xampp\htdocs\www\vroom'
$log = Join-Path $root '.runtime\preview-watchdog.log'
$tools = Join-Path $root '.runtime\tools'

function Write-Log($message) {
    "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $message" | Add-Content -Path $log
}

function Test-Http200($url) {
    try {
        $r = Invoke-WebRequest -Uri $url -TimeoutSec 6 -UseBasicParsing
        return ($r.StatusCode -eq 200)
    } catch {
        return $false
    }
}

Set-Location $root
$env:MIX_ENV = 'dev'
$env:VS_SKIP_WATCHERS = '1'

# 1) Phoenix app on :4000
if (-not (Test-Http200 'http://127.0.0.1:4000/health')) {
    $busy = netstat -ano | Select-String ':4000' | Select-String 'LISTENING'
    if (-not $busy) {
        Write-Log 'app down: starting mix phx.server'
        Start-Process -FilePath 'C:\ProgramData\chocolatey\lib\elixir\tools\bin\mix.bat' `
            -ArgumentList 'phx.server' -WorkingDirectory $root -WindowStyle Hidden
    } else {
        Write-Log 'app: port 4000 busy but health not 200 (leaving it alone)'
    }
}

# 2) Named Cloudflare tunnel
if (-not (Test-Http200 'http://127.0.0.1:20248/ready')) {
    $cf = Get-Process cloudflared -ErrorAction SilentlyContinue
    if (-not $cf) {
        Write-Log 'tunnel down: starting named cloudflared'
        Start-Process -FilePath (Join-Path $tools 'cloudflared.exe') `
            -ArgumentList @(
                'tunnel',
                '--config', (Join-Path $tools 'vroom-tunnel.yml'),
                '--no-autoupdate',
                '--metrics', '127.0.0.1:20248',
                '--logfile', (Join-Path $tools 'vroom-named.log'),
                'run'
            ) -WorkingDirectory $root -WindowStyle Hidden
    } else {
        Write-Log 'tunnel: cloudflared running but not ready yet'
    }
}
