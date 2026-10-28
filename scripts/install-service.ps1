# Cai (hoac cai lai) Windows service "cntt-gateway" chay Caddy voi Caddyfile cua repo nay.
# Chay bang PowerShell "Run as Administrator":
#   powershell -ExecutionPolicy Bypass -File scripts\install-service.ps1
# Thay cac service cu (caddy-exam, caddy-loadbalance): validate -> dung + xoa service cu -> tao service moi -> khoi dong -> kiem tra.
# Cac site bi ngat khoang 10-20 giay. Neu Caddyfile loi thi dung ngay, KHONG dung gi den service dang chay.
# -DryRun: chi tim caddy.exe + validate, khong can Admin, khong dung gi den service.
param(
    [string]$Caddy = '',
    [string]$LegacyCaddyfile = 'E:\01-SonVD\00-dev\safe-exam\Caddyfile',   # dung de khoi phuc caddy-exam neu service moi loi
    [switch]$DryRun
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\_common.ps1"

$oldNames = @('caddy-exam', 'caddy-loadbalance')

$Caddy = Find-Caddy $Caddy
Write-Host "caddy.exe : $Caddy"
Write-Host "Caddyfile : $Caddyfile"

# --- gateway.env: tao tu mau neu chua co
if (-not (Test-Path $EnvFile)) {
    Copy-Item (Join-Path $Repo 'gateway.env.example') $EnvFile
    Write-Host "Da tao $EnvFile tu gateway.env.example - kiem tra duong dan ben trong." -ForegroundColor Yellow
}
$cfg = Read-GatewayEnv
foreach ($k in 'GATEWAY_DATA', 'GATEWAY_CA_DIR', 'GATEWAY_CA_CERT', 'GATEWAY_CA_KEY') {
    if (-not $cfg[$k]) { throw "gateway.env thieu $k" }
}
foreach ($k in 'GATEWAY_CA_DIR', 'GATEWAY_CA_CERT', 'GATEWAY_CA_KEY') {
    if (-not (Test-Path $cfg[$k])) { throw "Khong thay $($cfg[$k]) ($k trong gateway.env)" }
}
New-Item -ItemType Directory -Force $cfg['GATEWAY_DATA'] | Out-Null

# --- 1. validate truoc, loi thi dung (chua dong vao service nao)
if (-not (Test-Caddyfile $Caddy)) { throw 'Caddyfile loi, chua thay doi gi.' }
Write-Host 'Caddyfile hop le.' -ForegroundColor Green
if ($DryRun) { Write-Host 'DryRun: dung o day, khong thay doi service.'; return }

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { throw 'Can chay bang PowerShell "Run as Administrator".' }

# --- 2. dung + xoa service cu va service cung ten (neu co)
$hadLegacy = [bool](Get-Service -Name 'caddy-exam' -ErrorAction SilentlyContinue)
foreach ($n in ($oldNames + $ServiceName)) {
    $svc = Get-Service -Name $n -ErrorAction SilentlyContinue
    if (-not $svc) { continue }
    Write-Host "Dung service $n ..."
    if ($svc.Status -ne 'Stopped') {
        try { Stop-Service -Name $n -Force -ErrorAction Stop } catch { Write-Host "  Stop-Service: $($_.Exception.Message)" }
        try { $svc.WaitForStatus('Stopped', [TimeSpan]::FromSeconds(30)) } catch { Write-Host '  van chua dung sau 30s, se ket thuc tien trinh caddy.exe' }
    }
    Get-Process -Name caddy -ErrorAction SilentlyContinue | Stop-Process -Force
    sc.exe delete $n | Out-Null
    Write-Host "  da xoa $n"
}
Start-Sleep -Seconds 2   # cho Windows nha ten service va cong 80/443

try {
    # --- 3. tao service moi
    $bin = '"{0}" run --config "{1}" --adapter caddyfile --envfile "{2}"' -f $Caddy, $Caddyfile, $EnvFile
    New-Service -Name $ServiceName -BinaryPathName $bin -DisplayName 'CNTT gateway (Caddy reverse proxy)' `
        -Description 'Reverse proxy dung chung cho cac service cua Khoa CNTT (repo cntt-gateway)' `
        -StartupType Automatic | Out-Null
    # tu khoi dong lai sau 5 giay neu Caddy loi va thoat (toi da 3 lan, dem lai sau 1 ngay)
    sc.exe failure $ServiceName reset= 86400 actions= restart/5000/restart/5000/restart/5000 | Out-Null

    # --- 4. khoi dong + kiem tra
    Start-Service -Name $ServiceName
    (Get-Service -Name $ServiceName).WaitForStatus('Running', [TimeSpan]::FromSeconds(30))
    Start-Sleep -Seconds 6
    $st = (Get-Service -Name $ServiceName).Status
    Write-Host "Service $ServiceName : $st" -ForegroundColor $(if ($st -eq 'Running') { 'Green' } else { 'Red' })
    if ($st -ne 'Running') { throw "Service khong chay (trang thai $st)" }
    $ports = Get-NetTCPConnection -State Listen -LocalPort 80, 443, 7443, 7000, 2019 -ErrorAction SilentlyContinue | Select-Object -ExpandProperty LocalPort -Unique
    Write-Host ('Cong dang nghe: ' + (($ports | Sort-Object) -join ', '))
    $code = curl.exe -s -m 8 -o NUL -w '%{http_code}' http://127.0.0.1:7443/
    Write-Host "http://127.0.0.1:7443/ -> $code"
} catch {
    Write-Host "LOI: $($_.Exception.Message)" -ForegroundColor Red
    # khoi phuc: xoa service moi loi, dung lai caddy-exam (Caddyfile cu) de cac site khong bi tat
    sc.exe delete $ServiceName 2>&1 | Out-Null
    Get-Process -Name caddy -ErrorAction SilentlyContinue | Stop-Process -Force
    if ($hadLegacy -and (Test-Path $LegacyCaddyfile)) {
        Write-Host 'Khoi phuc service cu caddy-exam ...' -ForegroundColor Yellow
        Start-Sleep -Seconds 2
        $oldBin = '"{0}" run --config "{1}" --adapter caddyfile' -f $Caddy, $LegacyCaddyfile
        New-Service -Name 'caddy-exam' -BinaryPathName $oldBin -StartupType Automatic | Out-Null
        Start-Service -Name 'caddy-exam'
        Write-Host 'Da khoi phuc caddy-exam. Gui noi dung loi o tren de duoc ho tro.' -ForegroundColor Yellow
    }
    throw
}
Write-Host 'Xong. Kiem tra tat ca site: powershell -ExecutionPolicy Bypass -File scripts\check-sites.ps1'
