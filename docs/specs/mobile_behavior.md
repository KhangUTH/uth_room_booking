# Hành vi nghiệp vụ & vị trí thành phần Mobile

> Chỉ đọc mục tương ứng khi sửa luồng Lịch/Realtime, mạng/offline, Báo cáo sự cố, Kỹ thuật hoặc màn khởi động.

## Lịch & Realtime (`booking/`)
- Dùng ID Supabase để đối chiếu tài sản và ca bận. Màn Lịch nghe kênh ca trống theo ngày Việt Nam và loại tài nguyên đang xem, cùng kênh đăng ký riêng của tài khoản.
- Đổi ngày hoặc loại tài nguyên không đọc lại lịch cá nhân. Đơn đổi từ chờ duyệt sang đã duyệt vẫn giữ ca nên chỉ báo qua kênh riêng của chủ đơn.
- `core/realtime/foreground_realtime_refresh.dart` gom các tín hiệu gần nhau, làm mới khi app trở lại tiền cảnh và chỉ truy vấn định kỳ khi kênh mất kết nối.
- `BookingController` lọc danh mục theo vai trò, tính số tài sản còn trống theo ca, thực hiện gửi và hủy đăng ký. `ScheduleView` giữ lựa chọn ngày và ca. `ScheduleRefreshCubit` giữ trạng thái làm mới lịch cá nhân và ca trống.
- Lối tắt **Lịch của tôi** vẫn mở lịch cá nhân khi danh mục đang tải.

## Kết nối mạng & ngoại tuyến
- Dùng `AppConnectionCubit` và hộp nổi chung đặt trên `Navigator`: khi mất mạng, hộp đi theo người dùng qua các tab và màn hình; khi mạng trở lại, xác nhận xuất hiện một lần và bắt đầu mờ đi sau 1,5 giây. Android dùng trạng thái Internet đã được hệ điều hành xác thực.
- Lịch và Công việc giữ dữ liệu đã tải. Khi thiết bị online mà truy vấn vẫn lỗi kết nối, hai màn báo lỗi và cho thử lại ngay trong nội dung.

## Báo cáo sự cố (`incident_report/`)
- Form Báo cáo dùng trạng thái mạng chung để khóa gửi khi ngoại tuyến. Người dùng có thể đóng hộp bằng dấu **×** góc trên bên phải và giữ bản nháp.
- Khi gửi thất bại, form giữ nội dung, ảnh và hiện lỗi ngay dưới nút gửi. Lần gửi lại dùng cùng mã khi dữ liệu chưa thay đổi.
- `IncidentReportView.fromCatalog` chuyển danh mục phòng và thiết bị thành các lựa chọn cho báo cáo.

## Kỹ thuật (`technician/`)
- Dashboard và danh sách Công việc là hai widget tab riêng; `TechnicianWorkController` quản lý tải và làm mới cho cả hai tab.
- `technician/data/maintenance_proposal_store.dart` gửi đề xuất theo ID tài sản từ danh mục Supabase; controller giữ danh sách trong phiên và dữ liệu demo.
- Danh sách công việc và màn chi tiết chỉ tải định kỳ khi màn tương ứng đang hiện.

## Màn khởi động (`splash/`)
- `splash/widgets/splash_ring_painters.dart` vẽ vòng trang trí.
- `splash_lab_illustration.dart` nạp atlas hình UTH Lab và `splash_lab_painter.dart` tính chuyển động theo từng khung Flutter.
- Khi hệ thống yêu cầu giảm chuyển động, dùng ảnh tĩnh `splash_lab.png`.

## Thành phần phụ trách chính theo feature
- `auth/`: `login_password_options.dart` (tùy chọn dưới ô mật khẩu), `password_recovery_dialog.dart` (khôi phục mật khẩu, OTP, đặt mật khẩu mới).
- `booking/`: `booking_action_dialogs.dart` (hộp xác nhận), `my_bookings_section.dart` (lịch cá nhân; màn giữ lọc/thao tác), `booking_hint.dart` (lưu ý mở Lịch).
- `home/`: `HomeDashboard` theo dõi số liệu đặt lịch và mở trang Lịch sử.
- `incident_report/`: `incident_inline_menu.dart` (menu chọn vị trí và lớp học phần — cần đối chiếu lại với mã nguồn), `incident_report_controls.dart` (chọn loại sự cố, công tắc hỗ trợ trong giờ dạy).
- `notifications/`: `notice_search_filters.dart` (bộ lọc; màn giữ trạng thái lọc/thao tác), `notice_details_sheet.dart` (bảng chi tiết), `notice_navigation.dart` (mở đúng báo cáo/công việc/đề xuất), `notifications_view.dart` (hộp thư và thao tác).
- `profile/`: `profile_sections.dart` (nhóm/hàng thông tin Cá nhân), `profile_avatar_controller.dart` (nằm trong `presentation/`, quản lý tải/đổi avatar cho AppBar và trang Cá nhân).
- `technician/`: `technician_home_content.dart` (ghép dashboard, danh mục phụ trách, đề xuất bảo trì).
- `shared/`: `lib/shared/layouts/shell_catalog_content.dart` (Cubit danh mục và khung thử lại dùng chung qua `MainShell`); `MainShell` giữ trạng thái điều hướng và xử lý nút quay lại.