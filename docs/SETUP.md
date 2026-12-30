# Cài đặt UTH Lab sau khi pull

Hướng dẫn dành cho thành viên nhóm chạy mobile Flutter hoặc web quản trị trên máy cá nhân. Các lệnh bên dưới dùng PowerShell và bắt đầu ở thư mục gốc `uth_room_booking`.

## 1. Chuẩn bị

- Cài Git. Kiểm tra nhánh đang làm bằng `git branch --show-current`, rồi chạy `git pull --ff-only` trên nhánh nhóm đã thống nhất.
- **Mobile Android:** Cài Flutter SDK. CI của repo dùng Flutter **3.47.9** và `pubspec.yaml` yêu cầu Dart `^3.13.7`. Cài Android Studio, Android SDK và dùng JDK 17 theo cấu hình Android. Chạy `flutter doctor -v` và `flutter doctor --android-licenses` để kiểm tra công cụ và chấp nhận giấy phép.
- **Web admin:** Cài Node.js **22.12 trở lên** và npm. Kiểm tra bằng `node -v` và `npm -v`.
- Nếu cần đăng nhập và thử luồng thật, lấy cấu hình project Supabase được nhóm chỉ định và tài khoản thử đúng vai trò.

## 2. Chạy mobile trên Android

Mở máy ảo hoặc cắm điện thoại qua USB, bật **Gỡ lỗi USB** và chấp nhận hộp thoại trên thiết bị.

```powershell
cd mobile
flutter pub get
flutter devices
flutter run
```

Nếu có nhiều thiết bị, dùng `flutter run -d <device-id>`. Nếu nhóm dùng Supabase thử nghiệm, truyền cấu hình khi chạy:

```powershell
flutter run --dart-define=SUPABASE_URL=https://your-project.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=your-publishable-key
```

Khi bỏ qua hai tham số này, app dùng cấu hình mặc định trong mã. Android đã có `mobile/android/app/google-services.json` trong repo. Build iOS cần macOS và Xcode.

## 3. Chạy web quản trị

Mở terminal mới ở thư mục gốc. Tạo cấu hình lần đầu từ mẫu. Nếu file đã có, giữ lại và cập nhật giá trị cần thiết.

```powershell
if (!(Test-Path web/.env.local)) {
    Copy-Item web/.env.example web/.env.local
}
```

Mở `web/.env.local` và điền:

```dotenv
VITE_SUPABASE_URL=https://your-project.supabase.co
VITE_SUPABASE_PUBLISHABLE_KEY=your-publishable-key
VITE_TURNSTILE_SITE_KEY=
```

Điền site key Turnstile của nhóm nếu cần kiểm thử CAPTCHA. File cấu hình nằm ở `web/.env.local` vì Vite đọc biến môi trường từ thư mục `web/`.

```powershell
cd web/admin
npm ci
npm run dev
```

Mở địa chỉ Vite in trong terminal, thường là `http://localhost:5173`, rồi đăng nhập bằng tài khoản quản trị. Khởi động lại Vite sau khi sửa file môi trường.

## 4. Backend và kiểm tra

Để mobile và web dùng chung dữ liệu, trỏ cả hai về cùng một project Supabase. Khi dùng backend từ xa của nhóm, chạy mobile và web không yêu cầu Docker. Nếu cần dựng backend riêng, xem [tài liệu Supabase](../supabase/README.md) để chuẩn bị migrations, Edge Functions và cấu hình dịch vụ.

Chỉ dùng **publishable key** ở client. Giữ khóa quản trị Supabase, Gemini API key, khóa FCM service account và mật khẩu tài khoản thử ở ngoài Git. `web/.env.local` đã được Git bỏ qua.

| Nơi chạy | Lệnh kiểm tra |
| --- | --- |
| `mobile/` | `flutter analyze`, `flutter test` |
| `web/admin/` | `npm run lint`, `npm run build` |

Xem [kiểm thử tích hợp mobile](../mobile/integration_test/README.md) để chạy các luồng cần thiết bị và dữ liệu thử nghiệm.
