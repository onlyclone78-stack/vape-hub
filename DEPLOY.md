# Vape Hub V3 — Đăng ký, đăng nhập và token POST riêng

Bộ source mới dành cho GitHub → Vercel. Mỗi người đăng ký bằng email và mật khẩu, có workspace riêng, chỉ đọc account Roblox của mình. Token POST riêng được sinh ngẫu nhiên khi người dùng bấm tạo token sau khi đăng nhập.

## 1. Chạy SQL V2

Source đã cấu hình sẵn project URL và publishable key bạn cung cấp. Trong project Supabase:

1. Mở SQL Editor, tạo query mới.
2. Copy **toàn bộ** `database/schema.sql` từ ZIP này, dán và Run.
3. Chờ chạy thành công. Câu cuối là `commit;`, không có dấu ngoặc `)` rời ở phía sau.
4. Kiểm tra có bảng `public.vape_accounts_v2`. Schema `vape_private` chứa token hash; không expose schema private trong Data API.
5. Bật Data API, expose schema `public` để các function của bản này truy cập được.

SQL tạo table V2 và policy RLS theo `auth.uid()`. Chạy lại file SQL an toàn cho dữ liệu V2 đã có. Nó không xóa bảng cũ `vape_accounts`; dữ liệu cũ dùng chung không được tự gán cho người đăng ký mới.

## 2. Cấu hình đăng ký và email

Trong Supabase Authentication:

- Bật Email provider và cho phép đăng ký bằng email.
- Tắt **Confirm email** trong Authentication → Sign In / Providers → Email để đăng ký xong đăng nhập ngay. Đây là cấu hình ở Supabase, không phải một dòng chữ trong giao diện.
- Sau khi có domain Production của Vercel, đặt **Site URL** và **Redirect URLs** trong URL Configuration thành domain đó, ví dụ `https://vape-hub-kaitunrace.vercel.app`.
- Chức năng quên mật khẩu vẫn cần SMTP. Nếu dùng tính năng này, cấu hình Custom SMTP cho email khôi phục.
- Đặt giới hạn và chính sách mật khẩu trong Supabase phù hợp nhu cầu. Giao diện và backend của source yêu cầu mật khẩu đăng ký mới ít nhất 12 ký tự.

URL redirect khớp domain là cần thiết cho liên kết quên mật khẩu. Source nhận callback, xác minh session với Supabase rồi chuyển access/refresh token sang cookie HttpOnly.

## 3. Upload GitHub và import Vercel

1. Giải nén ZIP. Upload **các file và thư mục bên trong** lên GitHub, giữ đúng cấu trúc. Không chỉ upload file ZIP chưa giải nén.
2. Ở root repo phải có `vercel.json`, `api/`, `dist/`, `supabase_client.py`, `http_api.py`, `vape_core.py`.
3. Import repo tại https://vercel.com/new/import.
4. Framework Preset: **Other**.
5. Root Directory: thư mục chứa `vercel.json`.
6. Build Command: trống. Install Command: trống. Output Directory: **dist**. Source đã tạo sẵn các file HTML/CSS/JS để deploy trực tiếp.
7. Bấm Deploy. Dùng domain **Production** để chạy web và Lua.

Nếu thay source cũ, thay các API Python bằng bản mới trong ZIP này. Bản V2 có thêm `api/auth.py`, `api/token.py` và `supabase_client.py`. Các biến token dùng chung của bản cũ không còn được sử dụng.

Có thể đặt lại hai Environment Variables sau trên Vercel để quản lý cấu hình; source đã có giá trị mặc định đúng project bạn đưa:

```text
SUPABASE_URL=https://emivajinhhqrwgifwzmu.supabase.co
SUPABASE_PUBLISHABLE_KEY=sb_publishable_rXn91YlS7RWI4WyvK4D_zQ_UJYVQ5Y9
```

Đây là publishable key, không phải mật khẩu database. Bản V2 dùng publishable key + Supabase Auth + các function có quyền giới hạn. Không đặt `VAPE_LOCAL_DEV=1` trên Vercel; chế độ này chỉ dành cho server HTTP chạy ở máy phát triển. Khi sửa biến môi trường, redeploy để áp dụng.

## 4. Mỗi người tạo tài khoản riêng

1. Mở domain Vercel.
2. Bấm **Tạo tài khoản**.
3. Điền email, mật khẩu từ 12 ký tự và xác nhận mật khẩu.
4. Sau khi tạo thành công, web mở tài khoản ngay.
5. Tài khoản đã tạo trước lúc tắt Confirm email có thể cần quản trị viên kích hoạt trong Authentication → Users.

Nếu email không đến, kiểm tra Custom SMTP, hộp thư spam, Auth logs, Site URL và Redirect URLs. Không chia sẻ mật khẩu hoặc đăng nhập cùng một email cho nhiều người nếu muốn tách dữ liệu.

## 5. Tạo token POST

Sau khi đăng nhập:

1. Mở **Token & kết nối Lua**.
2. Bấm **Tạo token POST**.
3. Sao chép token hoặc cấu hình Lua được tạo sẵn.
4. Đặt cấu hình trước file `scripts/Get7V3.client.luau` và chạy script full đi kèm.

Ví dụ cấu hình:

```lua
getgenv().Kurinian = getgenv().Kurinian or {}
getgenv().Kurinian.Web = {
    Enabled = true,
    Url = "https://vape-hub-kaitunrace.vercel.app",
    Key = "vh_TOKEN_RIENG_CUA_BAN",
    Interval = 10,
    NotifyV3 = true
}
```

Token được sinh bằng bộ tạo ngẫu nhiên an toàn của Python với 32 byte ngẫu nhiên, có prefix `vh_`. Token đầy đủ chỉ hiện ngay lúc tạo; database chỉ lưu SHA-256 hash. Đóng hộp thoại xong không thể đọc lại token cũ; tạo token mới nếu đã mất.

Mỗi người có một token đang hoạt động. Dùng token đó trên các account Roblox thuộc workspace của mình. Tạo token mới thay thế token cũ; thu hồi token chặn các POST mới nhưng giữ dữ liệu đã lưu. Đăng xuất web không thu hồi token POST, nên các script đã cấu hình vẫn gửi được.

## 6. Dữ liệu được tách như thế nào

- Web A đọc bằng session của A, RLS chỉ trả hàng `owner_id = auth.uid()`.
- Token POST ánh xạ đến chủ sở hữu trong schema private. Không tin `owner_id` hoặc email do Lua gửi lên.
- Hai người có thể theo dõi cùng Roblox UserId trong hai workspace riêng mà không ghi đè nhau.
- Token POST chỉ có quyền gửi telemetry và báo hoàn tất V3; không dùng token đó để đọc dashboard hoặc quản lý token.
- Session nằm trong cookie **HttpOnly, Secure, SameSite=Lax** trên Production. API tự refresh session; frontend không lưu access/refresh token vào localStorage/sessionStorage.
- POST đăng nhập và thay/thu hồi token kiểm tra Origin cùng domain, header riêng và Content-Type JSON để chặn CSRF. API dashboard không mở CORS.
- Header CSP giới hạn script về cùng domain; JavaScript nằm trong file riêng, không dùng inline script. Có thêm X-Frame-Options, Referrer-Policy và HTTPS headers.
- Xác nhận V3 được giữ khi hop server; V1/V2 chưa được xác nhận không tính Done.
- Database giới hạn 600 yêu cầu ingest mỗi phút và 200 account Roblox mỗi workspace. Lịch sử và events có giới hạn để tránh tăng dữ liệu vô hạn. Tăng interval trong Lua nếu bạn chạy nhiều account.

Các cơ chế trên không đồng nghĩa với cam kết bảo mật tuyệt đối hoặc đã được kiểm toán độc lập. Người có token POST vẫn có thể gửi dữ liệu do họ tự khai; dashboard không phải dịch vụ xác minh độc lập trạng thái Roblox.

## 7. Kiểm tra sau deploy

- `/api/health` trả version 3 và auth `supabase`.
- Chưa đăng nhập: `/api/accounts` và `/api/token` phải trả 401.
- Tạo hai tài khoản email khác nhau, đăng nhập bằng hai trình duyệt/profile riêng. Mỗi bên tạo token riêng và gửi Lua; account của bên còn lại không xuất hiện.
- Thu hồi token, các POST mới dùng token đó phải nhận 401.
- Đăng xuất rồi mở lại dashboard: cần đăng nhập hoặc nhận lại session hợp lệ; dữ liệu không nằm trong HTML tĩnh.

Để dùng chế độ đăng ký ngay, Auth settings phải có mailer_autoconfirm=true. Nếu tùy chọn vẫn tắt, backend báo đăng ký chưa sẵn sàng và không tạo thêm tài khoản chờ email. Publishable key không cấp quyền thay schema hay cấu hình SMTP; các thay đổi này cần quyền quản trị Supabase.

## 8. Tests và sửa giao diện

```bash
python3 -m unittest discover -s tests -v
```

20 kiểm tra API: cookie, refresh, CSRF, user scope, thu hồi token, callback khác user, và không gửi token thô tới database.

43 kiểm tra database đã chạy trên embedded Postgres bằng PGlite: apply SQL hai lần, RLS A/B, token private, owner giả, replay, giữ V3, rotation/revocation và rate limit. Có thể tự chạy lại:

```bash
npm install --no-save @electric-sql/pglite
node tests/database.test.mjs
```

Sửa giao diện trong `app.template.html`, chạy `python3 build.py`, rồi commit lại cả `dist/index.html`, `dist/assets/app.js`, `dist/assets/style.css`. Server local để xem UI: `python3 dev_server.py` — chỉ dùng phát triển.

## Lỗi thường gặp

| Lỗi | Kiểm tra |
|---|---|
| Chưa có schema V2 / API 503 | Run toàn bộ SQL mới, bật Data API và expose public |
| Email không gửi hoặc báo email chưa được phép | Cấu hình Custom SMTP và xem Supabase Auth logs |
| Bấm link email quay sai domain | Site URL và Redirect URLs phải là domain Production hiện tại |
| Token cũ HTTP 401 | Token đã thay/thu hồi; lấy cấu hình token mới sau đăng nhập |
| Đăng nhập chung vẫn thấy chung dữ liệu | Mỗi người phải dùng email riêng, không chia sẻ cùng tài khoản web |
| HTTP 403 khi tạo token/login | Mở web trên chính domain Vercel, không mở HTML file:// hoặc domain proxy khác |
| HTTP 429 | Chờ hết giới hạn, tăng Interval; kiểm tra Auth limits và ingest limits |
| Còn giao diện bản cũ | Thay source, deploy lại và refresh; kiểm tra đang mở đúng domain Production |

Tài liệu chính thức:

- https://supabase.com/docs/guides/auth/passwords
- https://supabase.com/docs/guides/auth/auth-smtp
- https://supabase.com/docs/guides/database/postgres/row-level-security
- https://supabase.com/docs/guides/database/functions
- https://vercel.com/docs/functions/runtimes/python/api-directory

## Tên miền đích

Tên project/domain mong muốn là `vape-hub-kaitunrace` / `https://vape-hub-kaitunrace.vercel.app`. Đổi Project Name trong Vercel Settings → General và kiểm tra domain trong Settings → Domains. Thay tên package trong source không tự đổi domain Vercel. Sau khi domain hoạt động, cập nhật Site URL/Redirect URLs ở Supabase.


## V3: Group và thông báo Discord

Với database V2 đã có dữ liệu, chạy `database/migrations/003_groups_webhooks.sql` một lần trước khi deploy source V3. Với project mới, chạy toàn bộ `database/schema.sql`. Migration có thể chạy lại; không xóa account hay tiến độ.

Trong Vercel → Environment Variables, thêm **Secret**, chỉ ở Production:

```text
DISCORD_WEBHOOK_URL=<Discord webhook URL riêng của bạn>
```

URL này không được đưa vào GitHub, HTML, JavaScript hay Lua. API chỉ dùng HTTPS trên `discord.com/api/webhooks/…`, không nhận URL đích, embed, content, user hay role mention từ client. `allowed_mentions` khóa mọi loại ping và API tự xây thông báo từ snapshot đã lưu theo chủ token. Không có endpoint test gửi tùy ý.

Ở dashboard, vào Tài khoản để tạo/đổi tên/màu group, chọn nhiều account để chuyển group, thêm ghi chú và yêu thích. Group có tổng số account done/chưa done và tiến độ race. Bộ lọc Done yêu cầu có ít nhất một race trong config và tất cả race đó có `verified=true`, không dựa riêng vào state do client gửi.

Beli left / Fragments left là `max(0, target hiện tại - số dư)`, không phải ước tính chi phí cho toàn bộ quest tương lai. Dữ liệu chưa đọc được hiển thị dấu `—`.

Lua dùng cùng `Web.Url` và `Web.Key` cho `/api/telemetry` và `/api/webhook`. `NotifyV3=true` bật thông báo. Race đã có ở snapshot đầu không gửi hàng loạt; chỉ hoàn tất mới được đưa vào queue. Bản full gọi reporter ngay sau kiểm tra thành công V3. Queue local chỉ lưu tên race, không lưu key. DB giữ event theo workspace/account/race, khóa lease chống gửi đồng thời và lưu trạng thái sent chống gửi lặp qua rerun/hop. Event pending được trả cùng telemetry để lần chạy sau tiếp tục retry. Discord 429 được tôn trọng theo retry_after.

Giao diện Discord hiển thị trạng thái thông báo và cho tắt ở từng workspace. Sự kiện là thông tin do Lua cung cấp, không phải chứng nhận độc lập từ Roblox. Khi mạng ngắt đúng lúc Discord đã nhận nhưng server chưa ghi sent, lần retry có thể gửi lại; không có giao dịch nguyên tử giữa Discord và database.

```bash
npm test
node tests/database.test.mjs
LUAU_BIN=/path/to/luau python3 tests/run_reporter.py
```

`/api/groups` dùng cookie đăng nhập, CSRF cùng origin; ingest token không đọc hay sửa group. `/api/webhook` chỉ POST với Bearer token. Không gửi test message vào Discord trong bộ test tự động; request bên ngoài được mock.
