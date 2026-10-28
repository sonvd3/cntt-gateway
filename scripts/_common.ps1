# Ham dung chung cho cac script (dot-source: . "$PSScriptRoot\_common.ps1"). Chi dung ky tu ASCII de Windows PowerShell 5.1 doc dung.

$script:Repo = Split-Path $PSScriptRoot -Parent
$script:Caddyfile = Join-Path $Repo 'Caddyfile'
$script:EnvFile = Join-Path $Repo 'gateway.env'
$script:ServiceName = 'cntt-gateway'

function Find-Caddy([string]$Hint = '') {
    if ($Hint -and (Test-Path $Hint)) { return $Hint }
    $cmd = Get-Command caddy -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    foreach ($r in @("$env:LOCALAPPDATA\Microsoft\WinGet\Packages", 'C:\Users\sonvd\AppData\Local\Microsoft\WinGet\Packages')) {
        if (Test-Path $r) {
            $f = Get-ChildItem $r -Recurse -Filter caddy.exe -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($f) { return $f.FullName }
        }
    }
    throw "Khong tim thay caddy.exe. Cai: winget install CaddyServer.Caddy (hoac truyen -Caddy 'duong\dan\caddy.exe')"
}

# Doc gateway.env thanh hashtable (bo dong trong va dong bat dau bang #)
function Read-GatewayEnv {
    if (-not (Test-Path $EnvFile)) { throw "Chua co $EnvFile (sao chep tu gateway.env.example, hoac chay install-service.ps1)" }
    $h = @{}
    foreach ($line in Get-Content $EnvFile -Encoding UTF8) {
        if ($line -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$') { $h[$Matches[1]] = $Matches[2] }
    }
    return $h
}

# Dat bien moi truong cua tien trinh hien tai (caddy reload/adapt khong co --envfile)
function Set-GatewayEnv {
    $h = Read-GatewayEnv
    foreach ($k in $h.Keys) { Set-Item -Path "Env:$k" -Value $h[$k] }
    return $h
}

# Chay lenh native, tra ve @{Code; Out}. Caddy ghi log ra stderr; PS 5.1 coi do la loi neu $ErrorActionPreference = 'Stop'.
function Invoke-Native([string]$Exe, [string[]]$Arguments) {
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $out = & $Exe @Arguments 2>&1
    $code = $LASTEXITCODE
    $ErrorActionPreference = $old
    return @{ Code = $code; Out = $out }
}

function Test-Caddyfile([string]$Caddy) {
    Set-GatewayEnv | Out-Null
    $r = Invoke-Native $Caddy @('validate', '--config', $Caddyfile, '--adapter', 'caddyfile')
    if ($r.Code -ne 0) { $r.Out | ForEach-Object { Write-Host $_ }; return $false }
    return $true
}
