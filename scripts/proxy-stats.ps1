# Xem tai cua Caddy (service cntt-gateway) tren may chu: CPU, RAM, so ket noi, thoi gian phan hoi.
#   powershell -ExecutionPolicy Bypass -File scripts\proxy-stats.ps1 [-Every 5]
# -Every N: lap lai moi N giay (Ctrl+C de dung). Bo trong: chay mot lan.
param([int]$Every = 0)
. "$PSScriptRoot\_common.ps1"

$cfg = Read-GatewayEnv
$caddyLog = Join-Path $cfg['GATEWAY_DATA'] 'caddy.log'
$cores = (Get-CimInstance Win32_ComputerSystem).NumberOfLogicalProcessors
$clientPorts = 80, 443, 7443, 7000
$prev = $null

do {
    $svcPid = (Get-CimInstance Win32_Service -Filter "Name='$ServiceName'").ProcessId
    if (-not $svcPid) { Write-Host "$ServiceName KHONG chay!" -ForegroundColor Red; if ($Every) { Start-Sleep $Every; continue } else { break } }
    $p = Get-Process -Id $svcPid
    $conns = Get-NetTCPConnection -OwningProcess $svcPid -ErrorAction SilentlyContinue
    $est = @($conns | Where-Object State -eq 'Established')
    # Ket noi tu may khach (cong cua Caddy) va ket noi Caddy mo toi backend
    $client = @($est | Where-Object { $_.LocalPort -in $clientPorts })
    $backend = @($est | Where-Object { $_.LocalPort -notin $clientPorts })

    # % CPU cua Caddy giua hai lan do (tren toan bo CPU cua may)
    $cpu = '-'
    if ($prev -and $prev.Id -eq $p.Id) {
        $dt = ((Get-Date) - $prev.Time).TotalSeconds
        $cpu = '{0:N1}%' -f (($p.TotalProcessorTime - $prev.Cpu).TotalSeconds / $dt / $cores * 100)
    }
    $prev = @{ Id = $p.Id; Cpu = $p.TotalProcessorTime; Time = Get-Date }

    $t = (curl.exe -s -k --ssl-no-revoke -m 10 --resolve nopbai.ituhl.com:443:127.0.0.1 -o NUL -w '%{time_total}' https://nopbai.ituhl.com/) -as [double]
    $errs = @(Get-Content $caddyLog -Tail 2000 -ErrorAction SilentlyContinue | Select-String '"level":"error"').Count

    '{0:HH:mm:ss}  CPU {1,6}  RAM {2,4} MB  ket noi: khach {3,5} (IP khac nhau {4,4}), backend {5,4}, TIME_WAIT {6,5}  phan hoi {7:N3}s  loi(2000 dong log cuoi) {8}' -f `
        (Get-Date), $cpu, [math]::Round($p.WorkingSet64 / 1MB), $client.Count, @($client.RemoteAddress | Sort-Object -Unique).Count,
        $backend.Count, @($conns | Where-Object State -eq 'TimeWait').Count, $t, $errs

    if ($Every) { Start-Sleep $Every }
} while ($Every)
