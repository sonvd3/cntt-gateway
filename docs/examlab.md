# ExamLab (handin) sau cntt-gateway

Ứng dụng không tự chạy Caddy: container chỉ mở `127.0.0.1:7444`, Caddy của gateway trên Windows nhận kết nối của sinh viên rồi chuyển vào. Cấu hình nằm ở [`sites/examlab.caddy`](../sites/examlab.caddy).

## Vì sao bắt buộc phải có Caddy

Docker Desktop trên Windows che IP của mọi máy đi vào thẳng container (mọi sinh viên đều hiện `172.31.250.1`). Caddy chạy trực tiếp trên Windows nên thấy IP thật và gắn vào header `X-Forwarded-For`. Không có Caddy thì các chức năng theo IP và tên máy/MAC hỏng. Nếu bắt buộc chạy không có Caddy: đặt `IP_CHECKS=0`, đổi `ports` thành `"7443:7443"`, bỏ `TRUST_PROXY`.

```
Trình duyệt ──HTTPS :443 / HTTP :7443, :7000──► Caddy (Windows) ──HTTP──► container 127.0.0.1:7444
```

## Ràng buộc từ phía ứng dụng (đừng đổi)

| Thứ | Giá trị | Ghi chú |
|---|---|---|
| Backend | `127.0.0.1:7444` | Cổng container, chỉ mở cho máy này (`docker-compose.yml` của handin) |
| Subnet Docker | `172.31.250.0/24`, gateway `172.31.250.1` | Cố định trong compose |
| `TRUST_PROXY` | `172.31.250.1` | Container chỉ tin `X-Forwarded-For` từ gateway này. Kết nối từ Caddy trên Windows vào container luôn đến từ gateway này |
| Giới hạn upload | `max_size` ≥ `MAX_MB` | `MAX_MB` mặc định 100 trong compose; Caddy để 120MB |

**Không bao giờ mở cổng container ra LAN khi đang bật `TRUST_PROXY`:** sinh viên có thể tự gửi `X-Forwarded-For` giả.

## Lưu ý khi cấu hình

- Trỏ thẳng `127.0.0.1:7444`, không cho Caddy này gọi qua một Caddy khác, nếu không IP thật bị mất.
- Khối `http://:7443` phải khai báo giao thức `http://`, nếu không Caddy sẽ cố bật HTTPS trên cổng này.
- Tên `*.ituhl.com` cần DNS nội bộ (hoặc file `hosts`) trỏ về IP máy chạy Caddy, và máy khách phải cài `ca.crt` vào Trusted Root (`certutil -addstore Root ca.crt`, tải ở `http://<IP>/ca.crt`), nếu không trình duyệt cảnh báo.
- `http://<IP>:7443` và `:7000` (địa chỉ cũ của `vao-thi.bat`) chuyển hướng 301 sang `https://nopbai.ituhl.com`, giữ đường dẫn. Cổng 7000 chỉ còn để máy dùng `vao-thi.bat` cũ tới được trang mới. Khi không còn máy nào dùng, bỏ `:7000` khỏi `sites/examlab.caddy`.
- Phần kiểm tra bên dưới dùng `https://nopbai.ituhl.com` thay cho `http://<IP>:7443`.
- Firewall: nếu bật Windows Firewall, mở cổng (PowerShell Admin):
  `New-NetFirewallRule -DisplayName "Caddy" -Direction Inbound -Protocol TCP -LocalPort 80,443,7443,7000 -Action Allow`
- Curl kiểm tra trên Windows với tên miền nội bộ phải thêm `--ssl-no-revoke` (CA nội bộ không có danh sách thu hồi; trình duyệt không bị ảnh hưởng).

## Chuyển từ service `caddy-exam` cũ

Service `caddy-exam` cũ trỏ tới `E:\01-SonVD\00-dev\safe-exam\Caddyfile`. `scripts\install-service.ps1` gỡ nó và tạo service `cntt-gateway` trỏ tới Caddyfile của repo này. Chỉ gỡ thư mục `safe-exam\Caddyfile` cũ **sau** khi service mới chạy ổn, nếu không Caddy không khởi động được và mọi site chết theo.

## Kiểm tra sau khi chuyển

1. `curl -I http://127.0.0.1:7444/` trả 200 (container sống).
2. `curl -I http://<IP máy chủ>:7443/` trả 200 (qua Caddy). Hoặc chạy `scripts\check-sites.ps1`.
3. Từ một máy sinh viên mở `http://<IP máy chủ>:7443/`, đăng nhập ca thi thử, xem trang admin: cột IP phải là IP thật của máy đó. Nếu mọi máy đều hiện `172.31.250.1`, trang admin sẽ cảnh báo: Caddy chưa chạy hoặc bị bỏ qua.
4. Thử nộp một file `.zip` lớn hơn 30MB để chắc `MAX_MB` và `max_size` đã khớp.

## Khi đổi địa chỉ truy cập

Cookie phiên và mã thiết bị gắn với địa chỉ truy cập. Đổi từ `http://<IP>:7443` sang tên miền (hoặc ngược lại) thì mọi sinh viên mất phiên và phải xin mã cá nhân. Chỉ đổi giữa các ca thi, và nhớ sửa `SERVER` trong `tools/vao-thi.bat`.
