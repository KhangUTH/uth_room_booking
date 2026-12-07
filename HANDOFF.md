# Bàn giao UTH Lab

Đọc file này cùng [AGENTS.md](AGENTS.md) khi bắt đầu hoặc nối tiếp công việc ở một chat mới. Sau mỗi đầu việc hoàn tất, cập nhật mục liên quan với thay đổi, file chính, kết quả đã xác minh và việc còn chờ.

## Mobile

- **Stack đã xác minh:** Flutter, Dart, `flutter_bloc` 9.1.2, `supabase_flutter` và `http`. Đã gỡ dependency Riverpod và các provider của đợt chuyển dở. Giữ feature-first và `Navigator` + `AppRouter`. Xem [kiến trúc và danh sách thành phần](mobile/PROJECT_STRUCTURE.md#kiến-trúc-quản-lý-trạng-thái).
- **Xác thực:** `LoginBloc` điều phối đổi vai trò, sửa thông tin và gửi đăng nhập. Màn học vụ và bảng kỹ thuật dùng chung Bloc. Bộ kiểm thử riêng đạt 16/16.
- **Trang chủ và Lịch:** `BookingController` giữ đăng ký dùng chung. `ScheduleRefreshCubit` theo dõi riêng ca trống và lịch cá nhân, kể cả lỗi mạng và tải nền. Giữ phạm vi kênh Realtime theo tài khoản hoặc ngày và loại tài nguyên. Widget test xác minh lối tắt Lịch của tôi khi danh mục đang tải, giữ dữ liệu lúc ngoại tuyến và đồng bộ bù khi trở lại tiền cảnh.
- **Báo cáo và thông báo:** Các Cubit theo dõi gửi, tải ảnh, lịch sử và hủy báo cáo, giữ mã gửi với nội dung chưa đổi. `NoticeStore` phát trạng thái cho hộp thư và AppBar. Đã thêm widget test giả lập chạm push Android, xác nhận route mở đúng bản ghi theo ID. Lượt kiểm thử riêng cho lịch, shell, báo cáo và tra cứu hoạt động đạt 36/36 trước lượt toàn bộ.
- **Hồ sơ, kỹ thuật và danh mục:** Các Cubit phụ trách ảnh đại diện, liên hệ, tùy chọn push, tải danh mục, công việc và đề xuất bảo trì. Giữ các store và hợp đồng Supabase hiện có.
- **Kiểm tra cuối 08/12/2026:** `flutter analyze --no-pub` sạch, `flutter test --no-pub` đạt 91/91 và `git diff --check` sạch. Trên thiết bị Android đã build và cài APK debug, bài tích hợp qua ba vai trò mô phỏng đạt, gồm bước hỏi lịch trong UTH AI. Bốn bài tích hợp cần Supabase hoặc Gemini bị bỏ qua vì thiếu cấu hình thử nghiệm. Chưa xác minh push FCM thực tế hoặc Realtime với đơn Supabase thử nghiệm.
- **Việc còn chờ xác minh:** Chạy các ca live trong [hướng dẫn kiểm thử tích hợp](mobile/integration_test/README.md) khi có tài khoản, dữ liệu và project thử nghiệm phù hợp.

## Web admin và Supabase

- Mã web ở `web/admin/`. Cấu hình, migrations và Edge Functions dùng chung nằm ở `supabase/`. Khi tiếp tục, ghi mốc đã xác minh và việc còn chờ vào mục này.

## UTH AI

- **Chuyển sang Cubit:** `ChatController` giữ hội thoại theo phiên của `MainShell`. `ChatScreen` dùng `BlocBuilder`, còn bản nháp ảnh và tin trích dẫn thuộc widget. Giữ cơ chế hủy phản hồi, lưu lịch sử và các test trước đó. Đợt kiểm tra chung chat, tra ca trống, đặt lịch, shell và kỹ thuật đạt 60/60.

- Mã Flutter ở `mobile/lib/features/ai_chat/`. Edge Function xử lý câu hỏi công khai về UTH ở `supabase/functions/classify-uth-chat/`. Bộ test bao phủ gửi và dừng câu hỏi, bỏ phản hồi đến muộn, mở lại lịch sử, tra ca trống và chuyển bản nháp sang báo cáo.

## Tài liệu bàn giao

- **07/12/2026:** Tạo `HANDOFF.md` và thêm quy tắc đọc, cập nhật bàn giao sau mỗi đầu việc vào `AGENTS.md`. Khi nâng cấp xong và đã xác minh, cập nhật cả stack và quy ước liên quan trong `AGENTS.md`.
- **07/12/2026:** Ghi quyết định dừng đợt chuyển Riverpod và chọn BLoC/Cubit cho state nghiệp vụ mobile. Lượt này chỉ cập nhật tài liệu.

- **08/12/2026:** Hoàn thành đợt chuyển BLoC/Cubit, cập nhật `AGENTS.md` và tài liệu kiến trúc để dùng cho báo cáo.
