# Tổ chức tính năng

Màn hình nằm trong `presentation/` của tính năng tương ứng. Widget dành riêng cho một tính năng nằm trong `widgets/` của tính năng đó. AppBar, thanh điều hướng và `MainShell` nằm trong `lib/shared/layouts/`, còn widget được nhiều tính năng sử dụng nằm trong `lib/shared/widgets/`.

`profile/presentation/profile_avatar_controller.dart` quản lý trạng thái tải và đổi ảnh đại diện cho AppBar và trang Cá nhân. `booking/controllers/booking_controller.dart` thực hiện gửi và hủy đăng ký. Các hộp xác nhận nằm trong `booking/widgets/booking_action_dialogs.dart`.

Lịch dùng ID Supabase để đối chiếu tài sản và ca bận. Lịch, thông báo, lịch sử báo cáo và danh sách công việc nhận tín hiệu từ các kênh Supabase Realtime riêng. `core/realtime/foreground_realtime_refresh.dart` gom các tín hiệu gần nhau, làm mới khi app trở lại tiền cảnh và chỉ truy vấn định kỳ khi kênh mất kết nối.

`BookingController` lọc danh mục theo vai trò và tính số tài sản còn trống theo ca. `ScheduleView` giữ lựa chọn ngày, ca và trạng thái làm mới.

`ai_chat/` tách giao diện, mô hình tin nhắn, điều phối hội thoại và `ChatRepository`. Hội thoại hiện tại và lịch sử được giữ trong phiên đăng nhập. Tài khoản dùng Supabase mở trang Lịch hoặc form Báo cáo thật từ chat. Bản nháp sự cố chuyển mô tả và ảnh sang form để người dùng kiểm tra rồi gửi. Các thao tác mô phỏng chỉ dùng trong phiên demo.

Trong `ai_chat/widgets/`, `chat_avatar.dart` chứa robot, nút mở và hiệu ứng. `chat_welcome.dart` chứa màn chào và gợi ý theo vai trò. `chat_turn.dart` ghép bong bóng với thẻ kết quả. Thẻ bản nháp sự cố và form báo cáo mẫu nằm trong `chat_incident_draft_dialog.dart`. Hợp đồng `ChatRepository` nằm riêng với các triển khai trong `ai_chat/data/`.

Khi trợ lý đang soạn, nút Gửi đổi sang Dừng trả lời. Dừng sẽ hủy lượt đang chờ và yêu cầu mạng trên thiết bị, bỏ qua kết quả đến muộn, đồng thời giữ câu đang soạn trong ô nhập.

`ChatVoiceSheet` mở từ nút micro của ô chat, báo khi bắt đầu nghe và hiển thị lời nhận diện trong lúc giữ nút. `ChatVoiceInput` ưu tiên tiếng Việt ở chế độ đọc chính tả. Khi thả, app chờ kết quả cuối để gửi. Nếu chỉ có kết quả tạm hoặc thiết bị tự ngừng nghe khi đang giữ nút, app đưa văn bản vào ô nhập để người dùng kiểm tra. Phần nháp hiện có làm tiền tố cho lời nói. Quyền micro được hỏi khi bắt đầu nói. Khi đóng bảng, app hủy phiên đang nghe.

Ba vai trò dùng chung `ChatScreen`. Kỹ thuật viên nhận câu hỏi gợi ý về công việc và dùng `TechnicianChatRepository` để tra cứu danh sách theo quyền của tài khoản.

`GeminiChatRepository` gọi Edge Function `classify-uth-chat` để hiểu câu hỏi tự nhập hoặc chuyển từ giọng nói. Câu tra phòng rõ ràng và lượt bổ sung ngày, ca hoặc số người có thể đi thẳng tới luồng tra phòng. Các gợi ý của giao diện và lượt có ảnh vẫn được xử lý tại chỗ. Khi Gemini tạm lỗi, app giãn lượt gọi mới và dùng luồng tra cứu hiện có nếu hiểu được câu hỏi, kể cả khi còn phải hỏi thêm ca hoặc ngày.

Khi hỏi trạng thái đăng ký, app tra cứu đơn gần nhất theo loại tài nguyên được nhắc tới. Edge Function chặn các mẫu thông tin nhạy cảm thường gặp trước khi gọi Gemini và dùng `consume_uth_ai_request` để giới hạn 5 lượt gọi mỗi phút theo tài khoản trên tất cả tiến trình.

Câu hỏi nối tiếp về địa điểm dùng kết quả lịch ngay trước đó trong cuộc trò chuyện. App xử lý câu này tại chỗ, giữ chi tiết đăng ký trong app.

Lịch cá nhân và tra phòng dùng chung bộ đọc ngày. Lịch theo thứ hoặc ngày/tháng/năm truy vấn ngày tương ứng theo giờ Việt Nam và lọc theo tài khoản tại Supabase. Luồng tìm phòng chỉ tải các đăng ký của chính người dùng trong ngày cần tra để kiểm tra trùng ca.

Khi cần Gemini hiểu câu hỏi nối tiếp, app có thể gửi mã chủ đề công khai của lượt trước, ví dụ `university` hoặc `labHelp`. Lịch, báo cáo và công việc vẫn được tra theo quyền tài khoản và trình bày trong app.

Với câu hỏi công khai cần tổng hợp, Edge Function tìm dữ kiện trong `supabase/functions/classify-uth-chat/uth-knowledge.ts` và cho Gemini soạn câu trả lời từ các mục tìm thấy. App hiển thị nguồn UTH qua nút **Xem nguồn**. Để bổ sung chủ đề công khai, cập nhật tài liệu trong kho và triển khai lại Edge Function.

Supabase Cron đọc [danh mục Phòng Đào tạo UTH](https://daotao.ut.edu.vn/danh-sach-nganh-chuyen-nganh-dao-tao/) hằng ngày lúc 05:00 giờ Việt Nam và kiểm tra, lưu kết quả lúc 05:02. Tác vụ khóa 2026 giữ bản đọc thành công gần nhất nếu nguồn lỗi hoặc đổi cấu trúc. Edge Function có thể dùng bản dự phòng trong `uth-programs-2026.ts` khi chưa đọc được dữ liệu đã đồng bộ. Tổng ngành được tính từ danh mục, mỗi ngành chỉ tính một lần kể cả khi có nhiều chương trình.

`LabHelpChatRepository` trả lời quy định theo vai trò và tra báo cáo đã gửi của tài khoản. Gemini có thể nhận diện chủ đề hướng dẫn hoặc tra cứu. App tạo câu trả lời từ quy định đã định nghĩa, dữ liệu cá nhân được phân quyền và nguồn công khai của UTH.

`RoomAvailabilityChatRepository` tra phòng thật qua `BookingController` cho sinh viên và giảng viên. Khi câu hỏi chưa rõ, Gemini trả điều kiện ngày, ca và số người theo cấu trúc. Lượt bổ sung ca hoặc số người giữ ngày đã xác định nếu người dùng chưa nêu ngày khác. Gemini nhận câu hiện tại và cờ ngữ cảnh, còn kết quả tra cứu và các điều kiện của lượt trước được giữ trong app. Kết quả mở đúng ngày và ca trong Lịch để người dùng tự chọn và xác nhận đăng ký.

`UthCampusChatRepository` dùng chung câu trả lời cho câu hỏi về số lượng và danh sách cơ sở. Câu hỏi về một cơ sở cụ thể hiển thị riêng địa chỉ cơ sở đó. Danh mục đối chiếu ngày 29/11/2026 với [Thông tin tuyển sinh UTH 2024](https://tuyensinh.ut.edu.vn/wp-content/uploads/2024/07/THONG-TIN-TUYEN-SINH_UTH.pdf) và [trang liên hệ UTH](https://erp.ut.edu.vn/contactus).

`HomeDashboard` theo dõi số liệu đặt lịch và mở trang Lịch sử. `IncidentReportView.fromCatalog` chuyển danh mục phòng và thiết bị thành các lựa chọn phù hợp cho báo cáo. Các hàng và nhóm thông tin của trang Cá nhân nằm trong `profile/widgets/profile_sections.dart`.

Khi mở rộng một màn hình, giữ điều phối luồng và trạng thái cấp màn hình trong `presentation/`. Đặt form, danh sách, thẻ và hộp thoại có trách nhiệm riêng trong `widgets/` của tính năng. Giữ quy tắc nghiệp vụ và dữ liệu ở lớp hiện có của tính năng.

- `auth/` tách màn hình đăng nhập, xác thực Supabase và lưu phiên thiết bị.
- `booking/` tách danh mục tài sản, truy cập đơn Supabase, dữ liệu mẫu,
  quy tắc đặt lịch, màn Lịch, trang Lịch sử và widget hiển thị.
- `incident_report/` tách truy cập báo cáo và ảnh minh chứng khỏi form,
  danh sách và bảng chi tiết báo cáo sự cố.
- `home/` chứa Trang chủ. `notifications/` tách truy cập hộp thư, dữ liệu
  mẫu, màn danh sách và thẻ thông báo. `profile/` tách lưu ảnh đại diện
  khỏi màn Cá nhân.
- `technician/` chứa model, bộ lọc, lịch và chi tiết công việc. Dashboard và danh sách Công việc là hai widget tab riêng. `TechnicianWorkController` quản lý việc tải và làm mới danh sách cho cả hai tab.
- `splash/`, `room/` và `equipment/` chứa màn hình khởi động và các danh sách tài sản hiện có.

Menu chọn vị trí và lớp học phần nằm trong `incident_report/widgets/incident_inline_menu.dart`. Phần hiển thị danh sách lịch cá nhân và bộ lọc thông báo nằm trong `booking/widgets/my_bookings_section.dart` và `notifications/widgets/notice_search_filters.dart`. Hai màn hình tương ứng giữ trạng thái lọc và xử lý thao tác.

Trạng thái tải lại danh mục, dữ liệu đã tải và khung thử lại nằm trong `lib/shared/layouts/shell_catalog_content.dart`. `MainShell` dùng chung phần này cho các tab cần danh mục.

`technician/presentation/technician_home_content.dart` ghép dashboard, danh mục phụ trách và đề xuất bảo trì. `MainShell` giữ trạng thái điều hướng và xử lý nút quay lại.

`auth/widgets/login_password_options.dart` chứa các tùy chọn dưới ô mật khẩu. Hộp thoại khôi phục mật khẩu, xác minh OTP và đặt mật khẩu mới nằm trong `auth/widgets/password_recovery_dialog.dart`.

Bảng chi tiết mở từ hộp thư nằm trong `notifications/widgets/notice_details_sheet.dart`. Các nút chọn loại sự cố và công tắc hỗ trợ trong giờ dạy nằm trong `incident_report/widgets/incident_report_controls.dart`. Hộp lưu ý khi mở Lịch nằm trong `booking/widgets/booking_hint.dart`.

`notifications/presentation/notice_navigation.dart` mở đúng báo cáo, công việc hoặc đề xuất khi người dùng chọn thông báo. `notifications_view.dart` quản lý hộp thư và thao tác trên danh sách.

`technician/data/maintenance_proposal_store.dart` gửi đề xuất theo ID tài sản lấy từ danh mục Supabase. Controller giữ danh sách trong phiên và dữ liệu demo. Danh sách công việc và màn chi tiết chỉ tải định kỳ khi màn tương ứng đang hiện.

Phần vẽ vòng trang trí màn hình khởi động nằm trong `splash/widgets/splash_ring_painters.dart`. Tranh trường và hiệu ứng mây, nắng, cờ được vẽ trong `splash/widgets/splash_campus_painter.dart`. `splash/widgets/splash_greeting.dart` điều phối chuyển động và vẽ cử nhân vẫy chào.

App chỉ hỗ trợ Sinh viên, Giảng viên, Nhân viên kỹ thuật. Vai trò thật phải lấy từ backend đã xác thực. Xem `docs/PROJECT_AUDIT.md` để biết phạm vi còn thiếu.
`UthCampusChatRepository` cũng trả lời về Hiệu trưởng theo [tin UTH ngày 19/11/2026](https://tuyensinh.ut.edu.vn/uth-dat-ten-giang-duong-vinh-danh-pgs-ts-dong-van-huong/) và các hướng đào tạo CNTT theo [công bố tuyển sinh chính quy 2026](https://tuyensinh.ut.edu.vn/thong-bao-diem-chuan-trung-tuyen-dai-hoc-chinh-quy-tai-uth-nam-2026/). Môn học cụ thể được tra theo khóa ở [danh mục Phòng Đào tạo](https://daotao.ut.edu.vn/danh-sach-nganh-chuyen-nganh-dao-tao/).
