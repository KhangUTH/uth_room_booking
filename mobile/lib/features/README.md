# Tổ chức tính năng

Xem [kiến trúc BLoC/Cubit](../../PROJECT_STRUCTURE.md#kiến-trúc-quản-lý-trạng-thái) để tra thành phần quản lý trạng thái của từng tính năng.

Màn hình nằm trong `presentation/` của tính năng tương ứng. Widget dành riêng cho một tính năng nằm trong `widgets/` của tính năng đó. AppBar, thanh điều hướng và `MainShell` nằm trong `lib/shared/layouts/`, còn widget được nhiều tính năng sử dụng nằm trong `lib/shared/widgets/`.

`profile/presentation/profile_avatar_controller.dart` quản lý trạng thái tải và đổi ảnh đại diện cho AppBar và trang Cá nhân. `booking/controllers/booking_controller.dart` thực hiện gửi và hủy đăng ký. Các hộp xác nhận nằm trong `booking/widgets/booking_action_dialogs.dart`.

Lịch dùng ID Supabase để đối chiếu tài sản và ca bận. Màn Lịch nghe kênh ca trống theo ngày Việt Nam và loại tài nguyên đang xem, cùng kênh đăng ký riêng của tài khoản. Đổi ngày hoặc loại tài nguyên không đọc lại lịch cá nhân. Đơn đổi từ chờ duyệt sang đã duyệt vẫn giữ ca nên chỉ báo qua kênh riêng của chủ đơn. `core/realtime/foreground_realtime_refresh.dart` gom các tín hiệu gần nhau, làm mới khi app trở lại tiền cảnh và chỉ truy vấn định kỳ khi kênh mất kết nối.

`BookingController` lọc danh mục theo vai trò và tính số tài sản còn trống theo ca. `ScheduleView` giữ lựa chọn ngày và ca. `ScheduleRefreshCubit` giữ trạng thái làm mới lịch cá nhân và ca trống.

Ứng dụng dùng `AppConnectionCubit` và một hộp nổi chung đặt trên Navigator. Khi thiết bị mất mạng, hộp theo người dùng qua các tab và màn hình. Khi mạng trở lại, xác nhận xuất hiện một lần và bắt đầu mờ đi sau 1,5 giây. Android dùng trạng thái Internet đã được hệ điều hành xác thực. Lịch và Công việc giữ dữ liệu đã tải. Khi thiết bị online mà truy vấn vẫn lỗi kết nối, hai màn báo lỗi và cho thử lại ngay trong nội dung. Lối tắt **Lịch của tôi** vẫn mở lịch cá nhân khi danh mục đang tải.

Form Báo cáo dùng trạng thái mạng chung để khóa gửi khi ngoại tuyến. Người dùng có thể đóng hộp bằng dấu **×** ở góc trên bên phải và giữ bản nháp. Nếu thao tác gửi thất bại, form giữ nội dung, ảnh và hiện lỗi ngay dưới nút gửi. Lần gửi lại dùng cùng mã khi dữ liệu chưa thay đổi.

`ai_chat/` tách giao diện, mô hình tin nhắn, điều phối hội thoại và `ChatRepository`. Cuộc trò chuyện đang mở được giữ khi app xuống nền. Khi khởi động lại app, UTH AI mở một cuộc mới và các cuộc đã lưu nằm trong menu Lịch sử trò chuyện. `ChatHistoryStore` dùng bộ lưu trữ bảo mật để giữ thay đổi chờ gửi và tự thử đồng bộ lại theo khoảng chờ tăng dần khi app ở tiền cảnh. Lịch sử lưu văn bản, thẻ kết quả và ngữ cảnh để hỏi tiếp. Ảnh đính kèm nằm trong phiên hiện tại. Khi xóa tin, Supabase bỏ nội dung của lượt đó và giữ dấu xóa để bỏ qua các bản ghi đến muộn. Tài khoản dùng Supabase mở trang Lịch hoặc form Báo cáo thật từ chat. Bản nháp sự cố chuyển mô tả và ảnh sang form để người dùng kiểm tra rồi gửi. Các thao tác mô phỏng chỉ dùng trong phiên demo.

Trong `ai_chat/widgets/`, `chat_avatar.dart` chứa robot, nút mở và hiệu ứng. `chat_welcome.dart` chứa màn chào và gợi ý theo vai trò. `chat_turn.dart` ghép bong bóng với thẻ kết quả. Thẻ bản nháp sự cố và form báo cáo mẫu nằm trong `chat_incident_draft_dialog.dart`. Hợp đồng `ChatRepository` nằm riêng với các triển khai trong `ai_chat/data/`.

`ChatHistoryPrivacy` ẩn các mẫu thông tin nhạy cảm nhận diện được trước khi chuyển câu hỏi sang trợ lý hoặc ghi vào lịch sử. Supabase lọc lại khi nhận bản ghi từ app. Lịch sử mở với 20 cuộc gần nhất và 30 lượt gần nhất trong mỗi cuộc, tải trang kế tiếp theo thời điểm và ID khi người dùng chọn xem thêm.

`ChatHistoryStore` dùng bộ nhớ đệm bảo mật theo tài khoản để hiển thị các cuộc đã tải ngay khi mở lịch sử và làm mới ở nền. Có thể mở các lượt đã lưu trong lúc chờ mạng. Khi thử lại một lượt từ phiên trước mà ảnh không còn, người dùng chọn lại ảnh trước khi gửi. Khi mở bản nháp báo cáo từ lượt đã lưu, app cho chọn lại ảnh hoặc xác nhận tiếp tục không ảnh. Ô nhập của kỹ thuật viên hỗ trợ câu hỏi văn bản và giọng nói.

Trong Lịch sử trò chuyện, nhấn giữ một cuộc để chọn, rồi chạm thêm các cuộc cần xóa. Biểu tượng chọn tất cả và thùng rác nằm cạnh tiêu đề. Chọn tất cả rồi xác nhận xóa sẽ xóa cả cuộc đang mở và các cuộc chưa tải của tài khoản. Khi mất mạng, yêu cầu xóa được giữ để đồng bộ lại và xóa tất cả dùng thời điểm xác nhận để giữ các cuộc mới tạo sau đó.

Khi trợ lý đang soạn, nút Gửi đổi sang Dừng trả lời. Dừng sẽ hủy lượt đang chờ và yêu cầu mạng trên thiết bị, bỏ qua kết quả đến muộn, đồng thời giữ câu đang soạn trong ô nhập.

`ChatVoiceSheet` mở từ nút micro của ô chat, báo khi bắt đầu nghe và hiển thị lời nhận diện trong lúc giữ nút. `ChatVoiceInput` ưu tiên tiếng Việt ở chế độ đọc chính tả. Khi thả, app chờ kết quả cuối để gửi. Nếu chỉ có kết quả tạm hoặc thiết bị tự ngừng nghe khi đang giữ nút, app đưa văn bản vào ô nhập để người dùng kiểm tra. Phần nháp hiện có làm tiền tố cho lời nói. Quyền micro được hỏi khi bắt đầu nói. Khi đóng bảng, app hủy phiên đang nghe.

Ba vai trò dùng chung `ChatScreen`. Kỹ thuật viên nhận câu hỏi gợi ý về công việc và dùng `TechnicianChatRepository` để tra cứu danh sách theo quyền của tài khoản.

Kết quả giọng nói cuối sửa “ca chưa” và “buổi chưa” thành “ca trưa” hoặc “buổi trưa” khi câu đang chọn ca. Câu hỏi trạng thái như “đã đặt ca chưa?” và văn bản nhập bằng bàn phím giữ nguyên.

`LabActivityChatRepository` tra hộp thông báo bằng `NoticeStore` cho ba vai trò và đọc trạng thái đề xuất bằng `MaintenanceProposalController` cho kỹ thuật viên. Lượt hỏi tiếp giữ chủ đề để lọc thông báo đã đọc, chưa đọc hoặc lọc đề xuất theo tài sản và trạng thái. Từ kết quả có thể mở trực tiếp màn hình tương ứng.

`GeminiChatRepository` chỉ gọi Edge Function `classify-uth-chat` cho câu hỏi công khai về trường UTH, kể cả câu về ngành học có nhắc đến phòng máy hoặc thiết bị. Trợ lý xử lý lịch trống, đơn cá nhân, báo cáo và công việc bằng các nguồn dữ liệu của app. Bộ đọc tiếng Việt dùng chung hỗ trợ câu có dấu, không dấu, ngày viết bằng chữ và cách nói số người thường gặp. Lượt hỏi tiếp chỉ thay các chi tiết người dùng nêu.

Khi hỏi trạng thái đăng ký, app lấy đơn của tài khoản và đối chiếu tên hoặc mã phòng, thiết bị, kể cả với câu hỏi không dấu. Khi chỉ nêu tên phòng hoặc thiết bị, app ưu tiên đơn có ca sử dụng hôm nay, kể cả đơn bị từ chối. Nếu vẫn có nhiều đơn khớp, người dùng chọn ngày và ca ngay trong hội thoại. Khi câu hỏi chung không nêu tài nguyên, app xem đơn gần nhất. Edge Function chặn các mẫu thông tin nhạy cảm thường gặp trước khi gọi Gemini và dùng `consume_uth_ai_request` để giới hạn 5 lượt gọi mỗi phút theo tài khoản trên tất cả tiến trình.

Câu hỏi nối tiếp về địa điểm hoặc ca sử dụng dùng kết quả lịch ngay trước đó. App ghi nhớ ngày đã tra, kể cả khi hôm đó chưa có đơn, và giới hạn kết quả theo ca được hỏi. Khi người dùng chuyển sang tìm phòng trống, câu trả lời hỏi thêm về ca giữ ngày và số người của lượt tìm phòng. Câu chọn ca tiếp theo dùng lượt tìm phòng này. Khi tra báo cáo theo số thứ tự, app đối chiếu đúng danh sách đã hiển thị rồi lấy trạng thái mới nhất theo mã báo cáo và tài khoản.

Lịch cá nhân và tra phòng dùng chung bộ đọc ngày. Lịch theo thứ hoặc ngày/tháng/năm truy vấn ngày tương ứng theo giờ Việt Nam và lọc theo tài khoản tại Supabase. Luồng tìm phòng chỉ tải các đăng ký của chính người dùng trong ngày cần tra để kiểm tra trùng ca.

UTH AI nhận số ca viết bằng số hoặc chữ. Khi người dùng yêu cầu phòng máy, lượt hỏi tiếp giữ phạm vi phòng máy. Kết quả tìm phòng báo rõ các ca trùng với đơn cá nhân đang giữ chỗ.

Khi gọi Gemini cho câu hỏi nối tiếp về trường, app gửi câu hỏi hiện tại và mã chủ đề công khai của lượt trước, ví dụ `university` hoặc `universityMajors`. Khi câu hỏi dùng “ở đó”, app chỉ bổ sung tên cơ sở công khai nếu lượt trước đã xác định được cơ sở. Các câu hỏi mơ hồ về ứng dụng được hỏi lại tại chỗ.

Với câu hỏi công khai cần tổng hợp, Edge Function tìm dữ kiện trong `supabase/functions/classify-uth-chat/uth-knowledge.ts` và cho Gemini soạn câu trả lời từ các mục tìm thấy. App hiển thị nguồn UTH qua nút **Xem nguồn**. Để bổ sung chủ đề công khai, cập nhật tài liệu trong kho và triển khai lại Edge Function.

Supabase Cron đọc [danh mục Phòng Đào tạo UTH](https://daotao.ut.edu.vn/danh-sach-nganh-chuyen-nganh-dao-tao/) hằng ngày lúc 05:00 giờ Việt Nam và kiểm tra, lưu kết quả lúc 05:02. Tác vụ khóa 2026 giữ bản đọc thành công gần nhất nếu nguồn lỗi hoặc đổi cấu trúc. Edge Function có thể dùng bản dự phòng trong `uth-programs-2026.ts` khi chưa đọc được dữ liệu đã đồng bộ. Tổng ngành được tính từ danh mục, mỗi ngành chỉ tính một lần kể cả khi có nhiều chương trình.

`LabHelpChatRepository` giới thiệu UTH Lab theo vai trò, giữ chủ đề ứng dụng khi người dùng hỏi tiếp “tất cả”, trả lời quy định và tra báo cáo đã gửi của tài khoản. App xử lý trực tiếp phần giới thiệu rõ ràng. Gemini có thể nhận diện các chủ đề hướng dẫn hoặc tra cứu khác.

`AvailabilityChatRepository` tra phòng máy và thiết bị qua `BookingController` cho sinh viên và giảng viên. Lượt hỏi tiếp giữ ngày, ca, số người hoặc thiết bị đang tìm. Gemini nhận câu hiện tại và cờ ngữ cảnh, còn dữ liệu lịch bận và các điều kiện của lượt trước được giữ trong app. Thẻ kết quả mở đúng tab, ngày và ca trong Lịch để người dùng tự xác nhận đăng ký.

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

Cubit danh mục và khung thử lại nằm trong `lib/shared/layouts/shell_catalog_content.dart`. `MainShell` dùng chung phần này cho các tab cần danh mục.

`technician/presentation/technician_home_content.dart` ghép dashboard, danh mục phụ trách và đề xuất bảo trì. `MainShell` giữ trạng thái điều hướng và xử lý nút quay lại.

`auth/widgets/login_password_options.dart` chứa các tùy chọn dưới ô mật khẩu. Hộp thoại khôi phục mật khẩu, xác minh OTP và đặt mật khẩu mới nằm trong `auth/widgets/password_recovery_dialog.dart`.

Bảng chi tiết mở từ hộp thư nằm trong `notifications/widgets/notice_details_sheet.dart`. Các nút chọn loại sự cố và công tắc hỗ trợ trong giờ dạy nằm trong `incident_report/widgets/incident_report_controls.dart`. Hộp lưu ý khi mở Lịch nằm trong `booking/widgets/booking_hint.dart`.

`notifications/presentation/notice_navigation.dart` mở đúng báo cáo, công việc hoặc đề xuất khi người dùng chọn thông báo. `notifications_view.dart` quản lý hộp thư và thao tác trên danh sách.

`technician/data/maintenance_proposal_store.dart` gửi đề xuất theo ID tài sản lấy từ danh mục Supabase. Controller giữ danh sách trong phiên và dữ liệu demo. Danh sách công việc và màn chi tiết chỉ tải định kỳ khi màn tương ứng đang hiện.

Phần vẽ vòng trang trí màn hình khởi động nằm trong `splash/widgets/splash_ring_painters.dart`. `splash_lab_illustration.dart` nạp atlas hình UTH Lab và `splash_lab_painter.dart` tính chuyển động theo thời gian của từng khung Flutter. Khi hệ thống yêu cầu giảm chuyển động, màn khởi động dùng ảnh tĩnh `splash_lab.png`.

App chỉ hỗ trợ Sinh viên, Giảng viên, Nhân viên kỹ thuật. Vai trò thật phải lấy từ backend đã xác thực. Xem `docs/PROJECT_AUDIT.md` để biết phạm vi còn thiếu.
`UthCampusChatRepository` cũng trả lời về Hiệu trưởng theo [tin UTH ngày 19/11/2026](https://tuyensinh.ut.edu.vn/uth-dat-ten-giang-duong-vinh-danh-pgs-ts-dong-van-huong/) và các hướng đào tạo CNTT theo [công bố tuyển sinh chính quy 2026](https://tuyensinh.ut.edu.vn/thong-bao-diem-chuan-trung-tuyen-dai-hoc-chinh-quy-tai-uth-nam-2026/). Khi chưa xác minh được môn học hoặc khóa được hỏi, câu trả lời dự phòng dẫn đến [danh mục Phòng Đào tạo](https://daotao.ut.edu.vn/danh-sach-nganh-chuyen-nganh-dao-tao/).
