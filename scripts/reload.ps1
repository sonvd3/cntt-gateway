# Kiem tra cu phap Caddyfile roi nap lai cau hinh vao service dang chay, KHONG ngat ket noi dang mo (an toan khi dang co ca thi).
#   powershell -ExecutionPolicy Bypass -File scripts\reload.ps1
# Loi cu phap thi dung ngay, Caddy dang chay van giu cau hinh cu. Neu doi bien trong gateway.env hoac cong lang nghe,
# can Restart-Service cntt-gateway (reload khong doi duoc admin va bien moi truong cua service).
param([string]$Caddy = '')
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\_common.ps1"

$Caddy = Find-Caddy $Caddy
if (-not (Test-Caddyfile $Caddy)) { throw 'Caddyfile loi, chua nap gi.' }
Write-Host 'Caddyfile hop le.' -ForegroundColor Green

$r = Invoke-Native $Caddy @('reload', '--config', $Caddyfile, '--adapter', 'caddyfile', '--address', '127.0.0.1:2019')
$r.Out | ForEach-Object { Write-Host $_ }
if ($r.Code -ne 0) { throw 'Nap lai that bai (service cntt-gateway co dang chay khong? Get-Service cntt-gateway)' }
Write-Host 'Da nap cau hinh moi.' -ForegroundColor Green
