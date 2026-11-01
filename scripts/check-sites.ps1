# Kiem tra moi site di qua Caddy tren may chu: ma tra ve va chung chi (CA noi bo hoac Let's Encrypt).
#   powershell -ExecutionPolicy Bypass -File scripts\check-sites.ps1
# Danh sach ten mien lay tu chinh Caddyfile (caddy adapt), khong can sua script khi them service.
# Dung --resolve nen khong phu thuoc DNS cua may chu. Thoat voi ma 1 neu co site loi (nghi la 5xx hoac khong ket noi duoc).
param(
    [string]$ServerIp = '192.168.1.241',
    [string]$Caddy = ''
)
. "$PSScriptRoot\_common.ps1"
$Caddy = Find-Caddy $Caddy
$cfg = Set-GatewayEnv

$r = Invoke-Native $Caddy @('adapt', '--config', $Caddyfile, '--adapter', 'caddyfile')
if ($r.Code -ne 0) { $r.Out | ForEach-Object { Write-Host $_ }; throw 'Caddyfile loi.' }
$json = ($r.Out | Where-Object { $_ -is [string] }) -join "`n" | ConvertFrom-Json
$servers = $json.apps.http.servers.PSObject.Properties.Value

$hosts = @($servers | ForEach-Object { $_.routes } | ForEach-Object { $_.match } | ForEach-Object { $_.host } | Where-Object { $_ } | Sort-Object -Unique)
# Cong HTTP dung rieng cho IP (khong 80/443, khong phai cong so lieu 127.0.0.1)
$ports = @($servers | ForEach-Object { $_.listen } | ForEach-Object { $_ } | Where-Object { $_ -match '^:(\d+)$' } |
    ForEach-Object { [int]($_ -replace '^:', '') } | Where-Object { $_ -notin 80, 443 } | Sort-Object -Unique)

$bad = 0
function Show($label, $code, $note) {
    $ok = ($code -match '^(200|30[1-8])$')
    if (-not $ok) { $script:bad++ }
    $c = if ($ok) { 'Green' } else { 'Red' }
    Write-Host ('{0,-38} {1,-4} {2}' -f $label, $code, $note) -ForegroundColor $c
}

foreach ($h in $hosts) {
    if ($h -like '*ituhl.com' -or $h -like '*.cntt.dhhl') {
        # chung chi do CA noi bo ky -> xac thuc bang ca.crt
        $code = curl.exe -s -m 10 --ssl-no-revoke --cacert $cfg['GATEWAY_CA_CERT'] --resolve "${h}:443:$ServerIp" -o NUL -w '%{http_code}' "https://$h/"
        Show "https://$h" $code '(CA noi bo)'
    } else {
        # chung chi Let's Encrypt -> xac thuc bang kho tin cay he thong
        $code = curl.exe -s -m 10 --ssl-no-revoke --resolve "${h}:443:$ServerIp" -o NUL -w '%{http_code}' "https://$h/"
        Show "https://$h" $code "(Let's Encrypt)"
    }
}
foreach ($p in $ports) {
    $code = curl.exe -s -m 10 -o NUL -w '%{http_code}' "http://${ServerIp}:$p/"
    Show "http://${ServerIp}:$p/" $code '(HTTP)'
}
$code = curl.exe -s -m 10 -o NUL -w '%{http_code}' "http://${ServerIp}/ca.crt"
Show "http://${ServerIp}/ca.crt" $code '(HTTP)'

if ($bad) { Write-Host "`n$bad site loi (502/504 thuong la may phia sau khong tra loi)." -ForegroundColor Red; exit 1 }
Write-Host "`nTat ca site OK." -ForegroundColor Green
