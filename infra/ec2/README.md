# Nginx trên EC2

Một EC2 chạy Nginx, hai bản Next.js và hai bản Node.js. PostgreSQL 17 chạy trên Amazon RDS Single-AZ ở Sydney, database chính tên `pccc`. Nginx dùng DNS
của Docker để cập nhật danh sách replica. Frontend gọi API qua Nginx nội bộ ở cổng
8080. Chỉ cổng 80 và 443 được publish. Cả hai backend dùng chung database, bucket S3 và volume cho tệp cũ.

Trỏ DNS A của hostname tới Elastic IP của EC2, mở TCP 80/443 và cài Docker Compose
2.24.4 trở lên. Bật overlay `compose.rds.yaml` sau cấu hình EC2. Cung cấp URL kết nối riêng `PCCC_RDS_URL` cho user ứng dụng, kèm `sslmode=verify-full&sslrootcert=/etc/ssl/pccc-rds-ca.pem`. Lưu CA bundle của AWS Sydney ở `/opt/pccc/rds-ca.pem`. Đặt biến `PCCC_DOMAIN` và mật khẩu DB ngẫu nhiên
`PCCC_LOCAL_DB_PASSWORD` trong file `.env` riêng của EC2. Export cùng
`PCCC_DOMAIN` trong shell. Bắt đầu trên máy mới khi cổng 80 còn trống:

```sh
: "${PCCC_DOMAIN:?export PCCC_DOMAIN trước khi chạy}"
sudo apt-get update && sudo apt-get install -y certbot
sudo mkdir -p /var/www/letsencrypt
sudo certbot certonly --standalone --cert-name "$PCCC_DOMAIN" -d "$PCCC_DOMAIN"
docker compose -f compose.yaml -f compose.ec2.yaml -f compose.rds.yaml up -d --build --wait
curl -fsS "https://$PCCC_DOMAIN/api/health"
```

Chuyển gia hạn sang webroot và reload Nginx sau mỗi lần gia hạn. Chạy ở root
repo từ một đường dẫn cố định với Certbot 2.3 trở lên:

```sh
sudo certbot reconfigure --cert-name "$PCCC_DOMAIN" --authenticator webroot \
  --webroot-path /var/www/letsencrypt \
  --deploy-hook "cd '$PWD' && docker compose -f compose.yaml -f compose.ec2.yaml exec -T nginx nginx -s reload"
sudo certbot renew --dry-run
```

Cấu hình OpenTofu trong thư mục này tạo EC2 ARM64 ở Sydney, ổ gp3 20 GiB,
Elastic IP, bucket S3 riêng và RDS PostgreSQL `db.t4g.micro` với 20 GiB gp3 mã hóa. Cổng 5432 chỉ tiếp nhận từ security group của EC2. Dùng subnet public có route qua Internet gateway.
Quản trị máy qua Systems Manager. State nằm ở thư mục local; lưu state an toàn
để quản lý đúng các tài nguyên đã tạo. Build image ARM64 trước khi chuyển lên EC2
vì máy t4g.micro chỉ có 1 GiB RAM. Bản ghi A tại Spaceship dùng giá trị output
`dns_a_record`. DNS và chứng chỉ chỉ cấu hình sau khi cấp IP thành công.

Trên máy triển khai, tệp hồ sơ cơ sở được lưu vào bucket private khi đã đặt
`FACILITY_ATTACHMENT_BUCKET`. Các bản ghi cũ trỏ tới volume vẫn đọc từ volume.
RDS giữ bản sao lưu tự động 7 ngày. Script `backup.sh pccc` dùng file
`/opt/pccc/rds-client.env` (quyền 0600, biến kết nối libpq) để sao lưu thêm vào S3.
Khi chạy trên EC2 đã triển khai, dùng `cd /opt/pccc && docker compose ps` để đọc
đúng các overlay đã cấu hình trong `.env`.

Volume PostgreSQL cũ trên EBS giữ trạng thái tại thời điểm chuyển. Nếu cần
quay lại sau khi RDS đã nhận giao dịch mới, phải đồng bộ các thay đổi đó trước
khi mở quyền ghi trên database cũ.

Sau khi CI thành công trên main, GitHub Actions build hai image ARM64 theo commit SHA,
ghi gói vào S3 và gọi SSM document PCCC-DeployRelease. Deploy đọc cấu hình riêng
tại /opt/pccc, thay hai image rồi kiểm tra HTTPS. Nếu kiểm tra lỗi, script khởi động
lại phiên bản ứng dụng trước. Migration database cần tương thích với phiên bản trước
để rollback ứng dụng hoạt động. Khi cấp lại host, cài deploy.py vào
/usr/local/lib/pccc/deploy.py với owner root trước khi chạy CD.
