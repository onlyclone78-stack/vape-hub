# Vape Hub V2 — Private Workspaces

Full source GitHub → Vercel, Supabase Auth, email signup/login/recovery, per-user POST token and database RLS. Dashboard vẫn có khung nhiều account, stats và ảnh 7 race, tiến độ V3 và lịch sử.

Đọc **DEPLOY.md** để triển khai. Chạy **database/schema.sql** mới trước khi đăng nhập và tạo token. Tắt Confirm email trong Supabase để tạo tài khoản xong đăng nhập ngay. Quên mật khẩu vẫn cần SMTP. Tên miền đích: https://vape-hub-kaitunrace.vercel.app.

Source đã đặt project URL/publishable key được cung cấp. Token POST riêng tạo trong dashboard sau đăng nhập; không dùng token chung.

Không lưu session trong localStorage. Token database lưu hash; cookie session Production có HttpOnly/Secure/SameSite. Mọi bảng đọc theo RLS của người đăng nhập. Không có cam kết an toàn tuyệt đối hoặc kiểm toán độc lập.

Tests: `python3 -m unittest discover -s tests -v`. SQL isolation tests: `npm install --no-save @electric-sql/pglite` rồi `node tests/database.test.mjs`.


V3 bổ sung group lưu database, chuyển hàng loạt, ghi chú/yêu thích, lọc và sắp xếp account, tiến độ race đã xác nhận, Beli/Fragments left, cùng relay Discord bảo vệ bằng token. Đọc phần V3 trong [DEPLOY.md](DEPLOY.md) để chạy migration và đặt secret webhook.
