# Tổ chức tính năng (`mobile/lib/features/`)

Xem [kiến trúc BLoC/Cubit](../../PROJECT_STRUCTURE.md#kiến-trúc-quản-lý-trạng-thái) để tra state management và cây file đầy đủ.
App chỉ hỗ trợ 3 vai trò (**Sinh viên**, **Giảng viên**, **Nhân viên kỹ thuật**); vai trò thật luôn lấy từ backend đã xác thực. Xem `docs/PROJECT_AUDIT.md` cho phần còn thiếu.

## Quy ước thư mục con
- `presentation/`: bố cục màn hình, điều hướng, trạng thái cục bộ.
- `widgets/`: form, danh sách, thẻ, hộp thoại, bottom sheet riêng của tính năng.
- `controllers/`: Bloc/Cubit và điều phối trạng thái (ngoại lệ: `ProfileAvatarController` đang đặt tại `profile/presentation/profile_avatar_controller.dart`).
- `data/`: store, repository, truy cập Supabase.
- `models/`: kiểu dữ liệu bất biến của tính năng.
- Dùng chung: `lib/shared/layouts/` (`MainShell`, AppBar, thanh điều hướng, `shell_catalog_content.dart`) và `lib/shared/widgets/`.

## Danh sách tính năng
- `auth/`: đăng nhập Supabase, khôi phục mật khẩu/OTP, lưu phiên bảo mật (`LoginBloc`).
- `booking/`: danh mục tài sản, đăng ký/hủy lịch theo ca và ID Supabase, lịch cá nhân, lịch sử (`BookingController`, `ScheduleRefreshCubit`).
- `incident_report/`: gửi/hủy báo cáo sự cố và ảnh minh chứng qua Supabase (`IncidentSubmissionCubit`, `IncidentHistoryCubit`); thử lại giữ cùng mã gửi khi dữ liệu không đổi.
- `home/`: Trang chủ, số liệu đặt lịch và lối tắt mở Lịch sử / Lịch của tôi.
- `notifications/`: hộp thư qua `NoticeStore` (dạng snapshot, không phải Cubit) và mở chi tiết bản ghi từ thông báo.
- `profile/`: thông tin cá nhân, tùy chọn push, đổi mật khẩu và avatar dùng chung (`ProfileCubit`, `ProfileAvatarController`).
- `technician/`: dashboard, danh sách/chi tiết công việc và đề xuất bảo trì.
- `ai_chat/`: trợ lý UTH AI dùng chung 3 vai trò — **chỉ đọc** [`ai_chat/README.md`](ai_chat/README.md) khi sửa UTH AI, voice, lịch sử chat hoặc Edge Function `classify-uth-chat`.
- `splash/`: màn khởi động có chuyển động (tự dùng ảnh tĩnh `splash_lab.png` khi hệ thống giảm chuyển động).
- `room/`, `equipment/`: route danh sách tài sản, dùng chung danh mục Supabase từ `booking/data/asset_catalog.dart`.

## Lưu ý liên tính năng và tài liệu chi tiết
- Dữ liệu và triển khai mô phỏng dùng cho widget/unit test nằm trong [`test/fixtures/`](../../test/fixtures/). `MainShell` mặc định lấy dữ liệu từ store; các snapshot và nguồn cục bộ chỉ được truyền tường minh trong kiểm thử.
- **Chỉ đọc đúng mục tương ứng** trong [`docs/specs/mobile_behavior.md`](../../../docs/specs/mobile_behavior.md) khi sửa Lịch/Realtime, mạng/offline, Báo cáo sự cố, Kỹ thuật, Splash hoặc cần tra vị trí widget đặc thù.