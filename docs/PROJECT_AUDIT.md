# Rà soát dự án UTH Lab

**Cập nhật ngày 10/12/2026.** Tài liệu đối chiếu mã nguồn hiện tại và các kết quả kiểm thử đã ghi nhận.

## Cấu trúc hệ thống

| Thư mục | Trách nhiệm |
| --- | --- |
| `mobile/` | Ứng dụng Flutter cho Sinh viên, Giảng viên và Nhân viên kỹ thuật, có cấu hình Android và iOS. |
| `web/admin/` | Web quản trị viết bằng React và Vite. |
| `supabase/` | Cấu hình backend, migrations PostgreSQL, Edge Functions và các bài kiểm thử backend. Mobile và web sử dụng chung backend Supabase. |

Mobile tổ chức mã theo tính năng dưới `lib/features/`. Tùy nhu cầu, mỗi tính năng có `presentation/`, `widgets/`, `controllers/`, `models/` và `data/`. Router và tích hợp nền tảng nằm trong `core/`, thành phần giao diện dùng chung nằm trong `shared/`, còn màu và kiểu chữ nằm trong `theme/`.

Trạng thái nghiệp vụ dùng `flutter_bloc` với Bloc/Cubit. Widget giữ các lựa chọn hiển thị cục bộ, focus và animation. Điều hướng dùng `Navigator` và `AppRouter` qua `MaterialApp.onGenerateRoute`. `MainShell` hiển thị các tab theo vai trò bằng `IndexedStack`. Chi tiết từng thành phần nằm trong [tài liệu kiến trúc mobile](../mobile/PROJECT_STRUCTURE.md#kiến-trúc-quản-lý-trạng-thái).

## Nghiệp vụ đã triển khai trong mã

| Phân hệ | Hiện trạng |
| --- | --- |
| Xác thực và hồ sơ | Đăng nhập Supabase cho ba vai trò mobile, khôi phục phiên, đặt lại mật khẩu, cập nhật hồ sơ và ảnh đại diện. |
| Phòng máy, thiết bị và đăng ký | Danh mục dùng chung, tra ca trống, gửi đơn, xem trạng thái và lịch sử, hủy đơn theo điều kiện. Web quản trị xử lý duyệt hoặc từ chối. |
| Báo cáo và công việc kỹ thuật | Sinh viên và giảng viên gửi sự cố kèm ảnh tùy chọn. Kỹ thuật viên nhận và hoàn tất công việc. Web theo dõi tiến độ và xử lý đề xuất bảo trì. |
| Thông báo và kết nối | Có hộp thư trong app, push Android và cập nhật realtime ở các luồng đã tích hợp. Mobile có hộp trạng thái kết nối dùng chung và giữ dữ liệu đã tải ở các màn hỗ trợ. |
| Web quản trị | Có tổng quan, quản lý người dùng, phòng và thiết bị, theo dõi sự cố, quản lý đăng ký và đề xuất bảo trì. |

## UTH AI

UTH AI hướng dẫn sử dụng UTH Lab theo vai trò, tra cứu dữ liệu qua các repository của app và trả lời câu hỏi công khai về trường. Các luồng tra cứu hỗ trợ câu hỏi nối tiếp như đổi ngày hoặc ca. Với thông tin công khai, Edge Function `classify-uth-chat` dùng dữ kiện UTH và gọi Gemini khi cần tổng hợp. Các câu có dữ kiện phù hợp có thể trả lời trực tiếp kèm nguồn. Hội thoại có lịch sử, bộ nhớ đệm theo tài khoản và thao tác dừng hoặc thử lại.

Bộ đánh giá hiện có 36 tình huống. Đã xác minh trên Android luồng tra hai ca đăng ký thật rồi hỏi tiếp về một ca. Lượt chạy lại ngày 10/12 ghi nhận HTTP 200 cho năm lượt tra cứu công khai và có bằng chứng hiển thị danh sách cùng nguồn Phòng Đào tạo ở lượt cuối. Cần đối chiếu thêm từng dữ kiện và URL trên giao diện. Xem [bộ câu hỏi](../mobile/integration_test/UTH_AI_TEST_CASES.md) và [kết quả từng lượt](../mobile/integration_test/UTH_AI_TEST_RESULTS.md).

## Kiểm thử trước khi triển khai rộng

- Chạy các ca tích hợp còn lại với Supabase thử nghiệm, gồm phân quyền giữa các tài khoản, duyệt đăng ký và đồng bộ realtime, báo cáo và đề xuất bảo trì.
- Kiểm tra push FCM trên Android ở tiền cảnh, nền và khi mở thông báo. Dùng [kịch bản kiểm thử tích hợp](../mobile/integration_test/README.md) để đối chiếu.
- Chấm UTH AI trên dữ liệu thật theo cả ba vai trò, xác minh nguồn công khai và ghi độ trễ, tỷ lệ lỗi khi Gemini gián đoạn.
- Xác minh bản iOS trên thiết bị phù hợp trước khi phát hành cho nền tảng này.

Các mốc kiểm thử và công việc còn chờ được cập nhật trong [HANDOFF.md](../HANDOFF.md). Quy ước đóng góp nằm trong [AGENTS.md](../AGENTS.md).
