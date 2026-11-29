# Claude Usage Widget (Android)

Widget màn hình chính hiển thị mức dùng Claude Code (session 5 giờ và weekly 7 ngày) cho từng profile/tài khoản. Dữ liệu lấy từ endpoint `GET` của webhook receiver (ví dụ workflow n8n trong [`examples/n8n/claude-usage.json`](../../examples/n8n/claude-usage.json)), **không** gọi trực tiếp API Anthropic và không cần token Claude trên điện thoại.

Mỗi profile một dòng:

```
vccorp - 12% / 3h38 - 39% / 0.5d (!)
```

| Phần | Ý nghĩa |
|---|---|
| `vccorp` | tên profile, bỏ tiền tố `claude-` (`claude-vccorp` → `vccorp`) |
| `12% / 3h38` | % đã dùng của giới hạn 5 giờ / thời gian còn lại tới lúc reset |
| `39% / 0.5d` | % đã dùng của giới hạn 7 ngày / số ngày còn lại tới lúc reset |
| màu % | xanh < 70%, cam 70–89%, đỏ ≥ 90% |
| `(!)` | dữ liệu không còn đáng tin (xem [Khi nào hiện `(!)`](#khi-nào-hiện-)) |

Yêu cầu: Android 8.0 (API 26) trở lên.

## Cài đặt

### Cách 1: cài thẳng file APK có sẵn

Nếu đã có file `app/build/outputs/apk/debug/app-debug.apk` (do bạn hoặc người khác build), không cần Android Studio:

**Qua cáp USB (adb):**

```bash
# Trên điện thoại: Cài đặt → Thông tin điện thoại → chạm "Số hiệu bản tạo" 7 lần
# → Tuỳ chọn nhà phát triển → bật "Gỡ lỗi USB". Cắm cáp, chấp nhận hộp thoại RSA.
adb devices                                            # phải thấy thiết bị ở trạng thái "device"
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

`-r` cho phép cài đè bản cũ mà vẫn giữ cấu hình.

**Không dùng cáp:** gửi file `app-debug.apk` sang điện thoại (Google Drive, Telegram, Zalo, email, `adb push`…), mở file trong ứng dụng Tệp, cho phép *Cài ứng dụng không rõ nguồn gốc* với ứng dụng đang mở file khi được hỏi, rồi bấm **Cài đặt**. Google Play Protect có thể cảnh báo vì app chưa lên Play Store: chọn *Vẫn cài đặt*.

> File APK nằm trong thư mục `build/` nên **không** được commit vào git. Muốn chia sẻ cho người khác, gửi trực tiếp file hoặc đính kèm vào một GitHub Release.

### Cách 2: tự build

Cần **JDK 17+** và **Android SDK** (platform 35, build-tools). Gradle wrapper (Gradle 8.10.2, AGP 8.7.3, Kotlin 2.0.21) đã có sẵn, Gradle tự tải về ở lần chạy đầu.

**Android Studio:** *File → Open* thư mục `clients/android-widget`, đợi Gradle sync, cắm điện thoại rồi bấm **Run**.

**Dòng lệnh:**

```bash
cd clients/android-widget

# Chỉ đường dẫn tới Android SDK, chọn MỘT trong hai cách:
export ANDROID_HOME=$HOME/Android/Sdk                       # Linux (mặc định của Android Studio)
# export ANDROID_HOME=$HOME/Library/Android/sdk             # macOS
# hoặc: echo "sdk.dir=/đường/dẫn/tới/sdk" > local.properties  (file này bị .gitignore)

./gradlew assembleDebug        # → app/build/outputs/apk/debug/app-debug.apk
./gradlew installDebug         # build + cài thẳng lên thiết bị đang cắm (tương đương adb install)
```

Chỉ có SDK command-line tools (không có Android Studio) thì cài thêm các gói cần thiết:

```bash
sdkmanager "platforms;android-35" "build-tools;35.0.0" "platform-tools"
```

Bản debug được ký bằng debug key của máy build. Nếu cài bản build từ máy khác đè lên mà gặp lỗi `INSTALL_FAILED_UPDATE_INCOMPATIBLE` (khác chữ ký), gỡ bản cũ trước: `adb uninstall com.lamdt.cusage` (cấu hình trong app sẽ mất).

### Thêm widget ra màn hình chính

1. Mở app **Claude Usage** một lần, kiểm tra URL và bấm **Làm mới** để chắc chắn tải được dữ liệu (xem [Cấu hình](#cấu-hình)).
2. Nhấn giữ vùng trống trên màn hình chính → **Tiện ích / Widgets** → tìm **Claude Usage** → kéo ra màn hình.
3. Widget mặc định rộng 4×2 ô, kéo giãn được theo cả hai chiều. Mỗi profile một dòng.

## Hoạt động cùng plugin và webhook

Ba phần chạy độc lập, nối với nhau qua webhook receiver:

```
 Máy tính (mỗi tài khoản Claude Code = 1 profile)
 ┌─────────────────────────────────────────────┐
 │ plugin usage-webhook                        │
 │  systemd timer / launchd / cron, mỗi N phút │
 │  đọc OAuth token → GET api.anthropic.com    │
 │  /api/oauth/usage                           │
 └──────────────────┬──────────────────────────┘
                    │ POST payload JSON (schema 1)
                    ▼
 Webhook receiver (n8n)
 ┌─────────────────────────────────────────────┐
 │ POST /webhook/claude-usage → Redis          │
 │   key claude-usage-webhook_<email>          │
 │   (chỉ giữ payload mới nhất mỗi tài khoản)  │
 │ GET  /webhook/claude-usage → [{"data":[…]}] │
 └──────────────────┬──────────────────────────┘
                    │ GET (mỗi 15 phút / khi chạm widget)
                    ▼
 Điện thoại Android
 ┌─────────────────────────────────────────────┐
 │ WorkManager → tải JSON → cache trong        │
 │ SharedPreferences → vẽ lại widget           │
 └─────────────────────────────────────────────┘
```

1. **Plugin** (trên máy chạy Claude Code) gọi usage endpoint của Anthropic theo chu kỳ `setup` (mặc định 5 phút) và `POST` payload lên webhook. Xem [README gốc](../../README.md).
2. **Webhook receiver** lưu payload mới nhất của từng tài khoản và trả lại toàn bộ khi có `GET`. App chỉ đọc, không ghi gì lên webhook.
3. **App Android**:
   - Khi widget đầu tiên được thêm, app đăng ký một job định kỳ của WorkManager chạy **mỗi 15 phút** (mức tối thiểu Android cho phép), chỉ chạy khi có mạng. Gỡ widget cuối cùng thì job bị huỷ.
   - Mỗi lần chạy: `GET` URL đã cấu hình (timeout 15 s kết nối, 20 s đọc), lưu nguyên JSON và thời điểm tải vào cache, rồi vẽ lại mọi widget. Lỗi mạng/HTTP thì giữ dữ liệu cũ, ghi lại lỗi và để WorkManager thử lại.
   - **Chạm vào bất kỳ đâu trên widget** để làm mới ngay (job một lần). Ngoài ra Android tự gọi cập nhật widget khoảng 30 phút một lần; lần gọi đó chỉ tải lại nếu lần tải trước đã cách hơn 1 phút.
   - Thời gian còn lại (`3h38`, `0.5d`) được tính lại từ `resets_at` mỗi lần widget vẽ lại, không phải do webhook gửi sẵn.

Vì có hai chu kỳ nối tiếp, số liệu trên widget có thể trễ tối đa khoảng *chu kỳ plugin + 15 phút* (cộng thêm độ trễ do chế độ tiết kiệm pin của Android). Cần xem ngay thì chạm vào widget.

### Định dạng JSON app đọc được

App duyệt JSON và nhận mọi object có `five_hour`, `limits` hoặc `profile`, nên chấp nhận cả:

- `[ { "data": [payload, …] } ]` — đầu ra của workflow n8n mẫu
- `{ "data": [payload, …] }`
- `[payload, …]` hoặc một payload đơn

`payload` là đúng payload schema 1 của plugin. App dùng `profile`, `account`, `status`, `error`, `stale`, `ts`, `five_hour`, `seven_day` (nếu thiếu thì lấy từ `limits` với `kind` = `session` / `weekly_all`). Nếu bạn tự viết receiver, chỉ cần trả về một trong các dạng trên.

### Khi nào hiện `(!)`

Một dòng bị đánh dấu `(!)` khi có ít nhất một điều kiện:

- payload có `status` khác `ok`, `stale: true` hoặc có `error` (ví dụ `auth_expired` vì Claude Code đã tắt quá lâu);
- `ts` của payload cũ hơn ngưỡng cảnh báo (máy tính tắt, plugin ngừng gửi);
- lần tải thành công gần nhất của app cũ hơn ngưỡng (điện thoại mất mạng, webhook lỗi);
- đã qua giờ `resets_at` của giới hạn 5 giờ hoặc 7 ngày (số % hiển thị không còn đúng).

Khi chưa có dữ liệu nào và lần tải lỗi, widget hiện `(!) Lỗi: …` kèm hướng dẫn chạm để thử lại.

## Cấu hình

Mở app **Claude Usage** từ ngăn ứng dụng:

| Mục | Mặc định | Ghi chú |
|---|---|---|
| URL webhook | `USAGE_URL` trong `app/build.gradle.kts` | URL `GET` trả về danh sách payload, bắt đầu bằng `http://` hoặc `https://`. Nút **Dùng URL mặc định** điền lại giá trị lúc build (vẫn cần bấm **Lưu**). |
| Màu chữ | theo giao diện sáng/tối | mã `#RRGGBB` hoặc `#AARRGGBB`, hoặc chọn nhanh trong các ô màu. Chỉ đổi màu chữ thường; màu % vẫn theo mức dùng. |
| Ngưỡng cảnh báo | 30 phút | dữ liệu cũ hơn số phút này bị đánh dấu `(!)`. Nên đặt lớn hơn *chu kỳ plugin + 15 phút*. |

Bấm **Lưu** để áp dụng (widget vẽ lại ngay và tải dữ liệu mới). Phần xem trước trong app hiển thị đúng như widget. Cấu hình lưu trên máy, giữ nguyên khi cài đè bản mới (`adb install -r`).

### Đổi URL mặc định khi build

Để bản APK phát cho người khác trỏ sẵn tới receiver của họ, sửa `app/build.gradle.kts` trước khi build:

```kotlin
buildConfigField("String", "USAGE_URL", "\"https://<your-n8n>/webhook/claude-usage\"")
```

### Bảo mật endpoint GET

App gửi `GET` **không kèm header xác thực**. Nếu bật *Header Auth* cho node `GET` trong n8n, widget sẽ báo `HTTP 401/403`. Lựa chọn:

- Chỉ bật Header Auth cho node `POST` (để không ai giả mạo dữ liệu), để `GET` mở — chấp nhận rằng ai biết URL đều đọc được email và % sử dụng.
- Hoặc đặt `path` của node `GET` thành một chuỗi khó đoán (ví dụ `claude-usage-7f3a9c…`) và dùng URL đó trong app.

App cho phép `http://` (cleartext) để dùng được với receiver trong mạng LAN; khi đi qua internet nên dùng `https://`.

## Xử lý sự cố

| Hiện tượng | Kiểm tra |
|---|---|
| `(!) Lỗi: HTTP 404` | URL sai hoặc workflow n8n chưa được Activate |
| `(!) Lỗi: HTTP 401/403` | node `GET` đang bật xác thực (xem phần bảo mật ở trên) |
| Widget mãi hiện `Đang tải dữ liệu…`, app báo `Chưa có dữ liệu` dù tải thành công | JSON trả về không có object nào chứa `five_hour`/`limits`/`profile`; thử `curl <URL>` |
| Mọi dòng đều `(!)` | plugin không còn gửi: chạy `/usage-webhook:status` trên máy tính; hoặc payload `auth_expired` → mở Claude Code của tài khoản đó |
| Widget lâu không tự cập nhật | tắt tối ưu hoá pin cho app (*Cài đặt → Ứng dụng → Claude Usage → Pin → Không hạn chế*), đặc biệt trên Xiaomi/Oppo/Samsung |
| Thiếu một tài khoản | tài khoản đó chưa chạy `/usage-webhook:setup` hoặc chưa có lần gửi nào lên receiver |
