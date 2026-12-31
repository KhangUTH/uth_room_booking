# Cây thư mục và mã nguồn UTH Lab Mobile

Các đường dẫn trong cây tính từ thư mục `mobile/`. Tài liệu liệt kê toàn bộ file Dart trong `lib/`, `test/` và `integration_test/`, cùng các file cấu hình và mã Android/iOS chính. Các thư mục build, cache và file sinh tự động được lược khỏi cây.

- `lib/features/` chứa các tính năng. `presentation/` ghép màn hình, `widgets/` chứa phần giao diện nhỏ, `controllers/` điều phối trạng thái, `data/` truy cập dữ liệu và `models/` định nghĩa kiểu dữ liệu.
- `lib/core/` chứa route và kết nối với hệ điều hành. `lib/shared/` chứa giao diện và tiện ích thật sự dùng chung. `lib/theme/` tập trung màu và cỡ chữ.
- Trang mời đi kèm mobile nằm tại `web/invite/join/` ở gốc dự án. Triển khai cùng lúc `index.html`, `qrcode.js` và `LICENSE-qrcode.txt` để tạo QR cục bộ.
- Phần Supabase dùng chung nằm ở thư mục `supabase/` tại gốc dự án.

## Kiến trúc quản lý trạng thái

UTH Lab Mobile dùng kiến trúc feature-first với `flutter_bloc` 9.1.2. Widget tiếp nhận thao tác, gọi Cubit hoặc gửi event cho Bloc. Lớp điều phối gọi store hoặc repository hiện có, sau đó phát trạng thái để giao diện cập nhật. `BlocBuilder` dựng giao diện từ trạng thái, `BlocSelector` chọn phần dữ liệu cần theo dõi và `BlocConsumer` xử lý hiệu ứng như mở route sau khi xác thực. Điều hướng tiếp tục đi qua `Navigator` và `AppRouter`.

| Tính năng | Thành phần và trách nhiệm |
| --- | --- |
| Xác thực | `LoginBloc` xử lý đổi vai trò, chỉnh thông tin, gửi đăng nhập và nhận hồ sơ từ lớp xác thực. Màn đăng nhập học vụ và bảng kỹ thuật viên dùng cùng Bloc với vai trò khởi tạo tương ứng. |
| Trang chủ và Lịch | `BookingController` là Cubit chứa đăng ký dùng chung cho lịch và số liệu trang chủ. `ScheduleRefreshCubit` giữ trạng thái tải và lỗi riêng cho lịch cá nhân và ca trống. Đăng ký kênh Realtime vẫn theo tài khoản hoặc ngày và loại tài nguyên. |
| Báo cáo sự cố | `IncidentSubmissionCubit` điều phối gửi và tiến trình tải ảnh. `IncidentHistoryCubit` giữ báo cáo đã gửi, làm mới, hủy và giữ mã gửi khi thử lại với cùng dữ liệu. Chi tiết đang mở theo dõi từng báo cáo. |
| Thông báo | `NoticeStore` phát snapshot hộp thư cho AppBar và màn Thông báo. Sự kiện chạm push từ Android chuyển ID vào route hiện có để mở đúng bản ghi. |
| Hồ sơ | `ProfileCubit` giữ thông tin liên hệ và tùy chọn push. `ProfileAvatarController` là Cubit giữ ảnh đại diện dùng chung trong phiên. |
| Kỹ thuật | Các Cubit của danh sách công việc, chi tiết công việc và đề xuất bảo trì phụ trách tải và cập nhật dữ liệu qua các store hiện có. |
| UTH AI | `ChatController` là Cubit theo phiên. Giao diện gửi, dừng, thử lại và chọn cuộc trò chuyện qua controller. `ChatRepository` xử lý câu hỏi và `ChatHistoryStore` quản lý đồng bộ lịch sử. Bản nháp ảnh và nội dung trích dẫn nằm trong màn chat. |

`MainShell` sở hữu các Cubit dùng chung theo phiên, gồm danh mục tài sản, đặt lịch hoặc công việc kỹ thuật, ảnh đại diện, thông báo và hội thoại UTH AI. Route con dùng lại instance khi cần. Widget sở hữu và đóng các Bloc/Cubit chỉ phục vụ một màn hoặc form. Focus, animation, chọn tab, ngày và ca hiển thị vẫn thuộc giao diện. Lớp Supabase và các hợp đồng repository tiếp tục phục vụ truy vấn, xác thực, lưu dữ liệu và Realtime.

```text
mobile/
├── android/
│   ├── app/
│   │   ├── src/
│   │   │   ├── debug/
│   │   │   │   └── AndroidManifest.xml  —  Khai báo cấu hình bổ sung khi chạy bản debug.
│   │   │   ├── main/
│   │   │   │   ├── kotlin/
│   │   │   │   │   └── com/
│   │   │   │   │       └── example/
│   │   │   │   │           └── uth_room_booking/
│   │   │   │   │               ├── AndroidNetworkStatus.kt  —  Theo dõi kết nối Internet đã được Android xác thực.
│   │   │   │   │               └── MainActivity.kt  —  Nối Flutter với quyền hệ thống, thông báo và Firebase trên Android.
│   │   │   │   ├── res/
│   │   │   │   │   ├── drawable/
│   │   │   │   │   │   ├── ic_notification.xml  —  Biểu tượng nhỏ dùng cho thông báo Android.
│   │   │   │   │   │   └── launch_background.xml  —  Nền khởi động mặc định của Android.
│   │   │   │   │   ├── drawable-v21/
│   │   │   │   │   │   └── launch_background.xml  —  Nền khởi động cho Android theo bộ tài nguyên v21.
│   │   │   │   │   ├── values/
│   │   │   │   │   │   └── styles.xml  —  Theme Android dùng khi khởi động và hiển thị app.
│   │   │   │   │   └── values-night/
│   │   │   │   │       └── styles.xml  —  Theme Android tương ứng khi hệ thống ở chế độ tối.
│   │   │   │   └── AndroidManifest.xml  —  Khai báo quyền, Activity và cấu hình ứng dụng Android.
│   │   │   └── profile/
│   │   │       └── AndroidManifest.xml  —  Khai báo cấu hình bổ sung khi chạy bản profile.
│   │   ├── build.gradle.kts  —  Cấu hình bản build, SDK và định danh ứng dụng Android.
│   │   └── google-services.json  —  Cấu hình Firebase client cho Android.
│   ├── build.gradle.kts  —  Cấu hình Gradle dùng chung cho Android.
│   └── settings.gradle.kts  —  Khai báo plugin Gradle và cấu trúc module Android.
├── assets/
│   └── images/
│       ├── ai_chat/  —  Chứa avatar và biểu tượng robot UTH AI.
│       ├── illustrations/  —  Chứa ảnh minh họa giao diện.
│       ├── logo/  —  Chứa logo dùng trong ứng dụng.
│       └── splash/  —  Chứa ảnh màn hình khởi động.
├── integration_test/
│   ├── account_roles_test.dart  —  Kiểm thử tích hợp đăng nhập và luồng tính năng theo vai trò.
│   ├── booking_realtime_test.dart  —  Kiểm thử kênh riêng và ca trống khi hủy đăng ký trên Supabase thử nghiệm.
│   └── README.md  —  Hướng dẫn chạy kiểm thử tích hợp và kiểm thử hệ thống.
├── ios/
│   ├── Flutter/
│   │   ├── AppFrameworkInfo.plist  —  Thông tin framework Flutter khi build iOS.
│   │   ├── Debug.xcconfig  —  Cấu hình biên dịch Flutter cho bản iOS debug.
│   │   └── Release.xcconfig  —  Cấu hình biên dịch Flutter cho bản iOS release.
│   ├── Runner/
│   │   ├── Base.lproj/
│   │   │   ├── LaunchScreen.storyboard  —  Dựng màn hình khởi động của iOS.
│   │   │   └── Main.storyboard  —  Khai báo giao diện gốc chứa màn hình Flutter.
│   │   ├── AppDelegate.swift  —  Khởi tạo Flutter và nối kênh quyền thiết bị trên iOS.
│   │   ├── Info.plist  —  Khai báo cấu hình ứng dụng và mô tả các quyền iOS.
│   │   └── SceneDelegate.swift  —  Quản lý vòng đời scene của ứng dụng iOS.
│   ├── Runner.xcodeproj/
│   │   └── project.pbxproj  —  Danh sách target, tài nguyên và các thiết lập build trong Xcode.
│   └── RunnerTests/
│       └── RunnerTests.swift  —  Chứa kiểm thử ở lớp iOS native.
├── lib/
│   ├── core/
│   │   ├── network/
│   │   │   ├── app_network_status.dart  —  Đọc trạng thái mạng của hệ điều hành và phát thay đổi cho app.
│   │   │   ├── paged_rows.dart  —  Đọc từng trang theo con trỏ cho lịch và thông báo.
│   │   │   ├── submission_id.dart  —  Tạo mã gửi cho báo cáo sự cố và đề xuất bảo trì.
│   │   │   └── connection_failure.dart  —  Phân loại lỗi kết nối cho thông báo và gửi báo cáo.
│   │   ├── platform/
│   │   │   └── app_permissions.dart  —  Gọi Android/iOS để đọc quyền, mở Cài đặt và xử lý sự kiện push.
│   │   ├── router/
│   │   │   ├── app_route.dart  —  Định nghĩa tên route và kiểu đối số truyền giữa các màn hình.
│   │   │   └── app_router.dart  —  Tạo màn hình theo route và nối dữ liệu theo tài khoản đăng nhập.
│   │   ├── text/
│   │   │   └── vietnamese_text.dart  —  Bỏ dấu tiếng Việt để nhận diện dữ liệu nhập.
│   │   └── README.md  —  Ghi chú về cấu trúc các thành phần nền tảng.
│   ├── features/
│   │   ├── ai_chat/
│   │   │   ├── controllers/
│   │   │   │   ├── chat_controller.dart  —  Gửi tin nhắn, thử lại, chuyển hội thoại và quản lý lịch sử trong phiên.
│   │   │   │   └── chat_voice_input.dart  —  Xin quyền micro và chuyển lời nói tiếng Việt thành nội dung nhập.
│   │   │   ├── data/
│   │   │   │   ├── availability_chat_repository.dart  —  Tra phòng máy và thiết bị còn trống theo ngày, ca.
│   │   │   │   ├── booking_status_chat_reply.dart  —  Tra trạng thái đúng đơn đăng ký của tài khoản.
│   │   │   │   ├── chat_history_store.dart  —  Đồng bộ lịch sử riêng của tài khoản và gửi lại thay đổi khi có mạng.
│   │   │   │   ├── chat_repository.dart  —  Định nghĩa giao diện nguồn phản hồi cho bộ điều phối chat.
│   │   │   │   ├── chat_plan.dart  —  Chọn và kiểm tra kế hoạch đọc, kết hợp lịch với danh sách còn trống.\n│   │   │   │   ├── chat_tool_call.dart  —  Kiểm tra lệnh tra cứu theo vai trò và chuyển tham số cho repository nội bộ.
│   │   │   │   ├── gemini_chat_repository.dart  —  Điều phối tra cứu nội bộ, Gemini Function Calling và thông tin công khai UTH.
│   │   │   │   ├── lab_activity_chat_repository.dart  —  Tra thông báo và đề xuất bảo trì, giữ ngữ cảnh câu hỏi nối tiếp.
│   │   │   │   ├── lab_help_chat_repository.dart  —  Hướng dẫn theo vai trò và tra tiến độ báo cáo của tài khoản.
│   │   │   │   ├── booking_chat_repository.dart  —  Tra lịch cá nhân, trạng thái đơn và hướng dẫn mở màn Lịch/Báo cáo.
│   │   │   │   ├── technician_chat_repository.dart  —  Lọc công việc kỹ thuật theo trạng thái hoặc mức gấp để trả lời.
│   │   │   │   └── uth_campus_chat_repository.dart  —  Trả lời về các cơ sở UTH từ thông tin công khai có dẫn nguồn.
│   │   │   ├── models/
│   │   │   │   ├── availability_question.dart  —  Phân tích ca, số người và tham chiếu đến kết quả tìm phòng.
│   │   │   │   ├── booking_asset_mention.dart  —  Chuẩn hóa câu hỏi và đối chiếu tên, mã phòng hoặc thiết bị.
│   │   │   │   ├── chat_history_entry.dart  —  Mã hóa lượt hỏi đáp và thẻ kết quả để mở lại từ lịch sử.
│   │   │   │   ├── chat_history_privacy.dart  —  Nhận diện và ẩn đầu vào nhạy cảm trước khi lưu lịch sử.
│   │   │   │   └── chat_message.dart  —  Định nghĩa tin nhắn, kiểu phản hồi và thông tin phòng trong chat.
│   │   │   ├── presentation/
│   │   │   │   └── chat_screen.dart  —  Dựng trang UTH AI và điều phối nhập liệu, lịch sử, đính kèm, điều hướng.
│   │   │   └── widgets/
│   │   │       ├── chat_avatar.dart  —  Hiển thị avatar, nút nổi và hiệu ứng gợn sóng, nháy mắt của robot.
│   │   │       ├── chat_bubble.dart  —  Dựng bong bóng tin nhắn và hiệu ứng ba chấm khi chờ phản hồi.
│   │   │       ├── chat_header.dart  —  Dựng AppBar UTH AI, nút quay lại và menu hội thoại.
│   │   │       ├── chat_history_sheet.dart  —  Hiển thị cuộc đang mở và danh sách cuộc trò chuyện trong phiên.
│   │   │       ├── chat_incident_draft_dialog.dart  —  Cho sửa, kiểm tra và xác nhận bản nháp báo cáo mẫu.
│   │   │       ├── chat_input_bar.dart  —  Dựng ô nhập, nút đính kèm, micro và nút gửi.
│   │   │       ├── chat_job_card.dart  —  Hiển thị công việc trong UTH AI và kiểm tra trạng thái trước khi mở.
│   │   │       ├── chat_voice_sheet.dart  —  Bảng nhập giọng nói bằng thao tác giữ và thả.
│   │   │       ├── chat_reply_cards.dart  —  Chọn thẻ phù hợp với phản hồi và chuyển thao tác về chat.
│   │   │       ├── chat_room_card.dart  —  Hiển thị phòng, ca, số máy trống và nút đặt trong chat.
│   │   │       ├── chat_turn.dart  —  Ghép câu hỏi, phản hồi, thẻ kết quả và nút sao chép của một lượt chat.
│   │   │       └── chat_welcome.dart  —  Hiển thị lời chào và các câu hỏi gợi ý theo vai trò.
│   │   ├── auth/
│   │   │   ├── controllers/
│   │   │   │   └── login_bloc.dart  —  Điều phối sự kiện đăng nhập và trạng thái theo vai trò.
│   │   │   ├── data/
│   │   │   │   ├── auth_store.dart  —  Đăng nhập Supabase bằng mã hoặc email, đọc hồ sơ, khôi phục mật khẩu và đăng xuất.
│   │   │   │   └── remembered_session_storage.dart  —  Lưu và khôi phục phiên ghi nhớ bằng bộ nhớ bảo mật.
│   │   │   ├── models/
│   │   │   │   └── user_role.dart  —  Định nghĩa ba vai trò mobile và cách nhận diện vai trò.
│   │   │   ├── presentation/
│   │   │   │   └── login_page.dart  —  Điều phối màn đăng nhập, chuyển vai trò và khôi phục phiên.
│   │   │   └── widgets/
│   │   │       ├── academic_login_form.dart  —  Dựng ô nhập tài khoản và mật khẩu cho sinh viên, giảng viên.
│   │   │       ├── login_password_options.dart  —  Hiển thị tùy chọn ghi nhớ đăng nhập và quên mật khẩu.
│   │   │       ├── password_field.dart  —  Che ngay ký tự và bật/tắt hiển thị mật khẩu khi đăng nhập hoặc khôi phục.
│   │   │       ├── password_recovery_dialog.dart  —  Dựng các bước nhập email, xác minh OTP và đặt lại mật khẩu.
│   │   │       └── technician_login_sheet.dart  —  Dựng bảng trượt đăng nhập dành cho nhân viên kỹ thuật.
│   │   ├── booking/
│   │   │   ├── controllers/
│   │   │   │   ├── group_invite_cubit.dart  —  Chỉ nhận mã mời, giữ tối đa 15 phút khi đổi tài khoản.
│   │   │   │   ├── group_booking_session.dart  —  Giao diện nguồn phiên nhóm cục bộ được tiêm trong kiểm thử.
│   │   │   │   ├── schedule_refresh_cubit.dart  —  Theo dõi tải ca trống và lịch cá nhân.
│   │   │   │   └── booking_controller.dart  —  Quản lý lịch cá nhân, ca trống, đăng ký, hủy và tra cứu lịch cho UTH AI.
│   │   │   ├── data/
│   │   │   │   ├── asset_catalog.dart  —  Tải danh mục phòng và thiết bị, cùng điều kiện sử dụng theo vai trò.
│   │   │   │   ├── booking_store.dart  —  Đọc, tạo, hủy lịch và tra ca bận, lớp học phần qua Supabase.
│   │   │   │   └── group_booking_errors.dart  —  Ánh xạ lỗi thao tác nhóm.
│   │   │   ├── models/
│   │   │   │   └── booking.dart  —  Định nghĩa tài sản, ca, trạng thái và câu hỏi tra cứu lịch.
│   │   │   ├── presentation/
│   │   │   │   ├── booking_history_page.dart  —  Hiển thị lịch sử đăng ký phòng và thiết bị.
│   │   │   │   └── schedule_view.dart  —  Điều phối màn Lịch với ngày, ca và ba mục Phòng máy, Thiết bị, Của tôi.
│   │   │   └── widgets/
│   │   │       ├── asset_catalog_list.dart  —  Tải và hiển thị danh mục dùng chung cho màn phòng và thiết bị.
│   │   │       ├── booking_action_dialogs.dart  —  Mở bảng xác nhận đăng ký và hộp thoại xác nhận hủy.
│   │   │       ├── booking_asset_card.dart  —  Hiển thị một phòng hoặc thiết bị cùng trạng thái của ca.
│   │   │       ├── booking_asset_list.dart  —  Ghép bộ chọn ca với danh sách tài sản có thể đăng ký.
│   │   │       ├── booking_calendar.dart  —  Hiển thị ngày và dấu chỉ báo lịch trong tuần.
│   │   │       ├── booking_category_tabs.dart  —  Dựng thanh chuyển nhóm lịch theo dạng tab bo tròn.
│   │   │       ├── booking_confirmation_sheet.dart  —  Xác nhận phòng hoặc thiết bị, số người hoặc lớp học phần trước khi gửi.
│   │   │       ├── booking_hint.dart  —  Hiển thị lưu ý lần đầu, thông báo thao tác và gợi ý đặt lịch.
│   │   │       ├── booking_history_card.dart  —  Hiển thị thông tin, trạng thái và chi tiết một lượt đăng ký.
│   │   │       ├── booking_panel.dart  —  Cung cấp kiểu khung nền và viền chung cho các thẻ lịch.
│   │   │       ├── booking_slot_picker.dart  —  Hiển thị các ca và số tài sản trống để người dùng chọn.
│   │   │       ├── booking_status_badge.dart  —  Dựng nhãn trạng thái nhỏ có màu theo dữ liệu đầu vào.
│   │   │       ├── group_invite_preview_panel.dart  —  Hiển thị lời mời đã tra cứu, sao chép mã và xác nhận tham gia.
│   │   │       ├── my_bookings_section.dart  —  Hiển thị danh sách Của tôi và bộ lọc tất cả ngày.
│   │   │       └── student_count_field.dart  —  Nhập số sinh viên, tăng giảm và kiểm tra sức chứa phòng.
│   │   ├── equipment/
│   │   │   └── presentation/
│   │   │       └── device_list_page.dart  —  Hiển thị danh mục thiết bị.
│   │   ├── home/
│   │   │   ├── presentation/
│   │   │   │   └── home_dashboard.dart  —  Dựng Trang chủ sinh viên và giảng viên, nối lịch, lịch sử và thông báo.
│   │   │   └── widgets/
│   │   │       ├── home_action_cards.dart  —  Dựng các thẻ lối tắt và hàng thẻ ở Trang chủ.
│   │   │       ├── home_notice_card.dart  —  Hiển thị tóm tắt một thông báo trên Trang chủ.
│   │   │       └── home_stats_card.dart  —  Hiển thị số lịch sắp tới, đang sử dụng và đã sử dụng.
│   │   ├── incident_report/
│   │   │   ├── controllers/
│   │   │   │   ├── incident_history_cubit.dart  —  Quản lý lịch sử, thử lại gửi và hủy báo cáo.
│   │   │   │   └── incident_submission_cubit.dart  —  Theo dõi thao tác gửi, tải ảnh và lỗi.
│   │   │   ├── data/
│   │   │   │   └── incident_report_store.dart  —  Tạo, đọc, hủy báo cáo và quản lý ảnh minh chứng qua Supabase.
│   │   │   ├── models/
│   │   │   │   └── incident_report.dart  —  Định nghĩa dữ liệu báo cáo, trạng thái và lựa chọn tài sản.
│   │   │   ├── presentation/
│   │   │   │   └── incident_report_view.dart  —  Điều phối tạo báo cáo, xem báo cáo đã gửi và làm mới trạng thái.
│   │   │   └── widgets/
│   │   │       ├── incident_inline_menu.dart  —  Dựng danh sách xổ xuống trong form báo cáo.
│   │   │       ├── incident_photo_field.dart  —  Hiển thị ảnh minh chứng, trạng thái tải và thao tác thay hoặc gỡ ảnh.
│   │   │       ├── incident_photo_picker.dart  —  Mở bảng chọn camera hoặc thư viện rồi đọc dữ liệu ảnh.
│   │   │       ├── incident_report_controls.dart  —  Dựng lựa chọn loại sự cố và công tắc hỗ trợ trong giờ dạy.
│   │   │       ├── incident_report_details_sheet.dart  —  Hiển thị chi tiết, ảnh minh chứng và thao tác của báo cáo.
│   │   │       ├── incident_report_connection.dart  —  Theo dõi kết nối thiết bị và hiển thị hộp ngoại tuyến khi tạo báo cáo.
│   │   │       ├── incident_report_form.dart  —  Dựng và xác thực form tạo báo cáo của sinh viên, giảng viên.
│   │   │       ├── incident_report_history.dart  —  Hiển thị danh sách Báo cáo của tôi.
│   │   │       ├── incident_report_labels.dart  —  Dựng nhãn trạng thái, tiêu đề trường và định dạng thời gian.
│   │   │       ├── incident_report_progress.dart  —  Hiển thị các bước chờ tiếp nhận, xử lý và hoàn tất.
│   │   │       └── incident_reporter_card.dart  —  Hiển thị avatar, tên và vai trò của người báo cáo.
│   │   ├── notifications/
│   │   │   ├── data/
│   │   │   │   └── notice_store.dart  —  Tải thông báo, lưu trạng thái đọc và đồng bộ tùy chọn push.
│   │   │   ├── models/
│   │   │   │   └── app_notice.dart  —  Định nghĩa dữ liệu và trường liên kết của thông báo.
│   │   │   ├── presentation/
│   │   │   │   ├── notice_navigation.dart  —  Mở đúng chi tiết báo cáo, công việc hoặc đề xuất từ thông báo.
│   │   │   │   └── notifications_view.dart  —  Điều phối hộp thư, tìm kiếm, lọc, đánh dấu và xóa thông báo.
│   │   │   └── widgets/
│   │   │       ├── notice_card.dart  —  Dựng thẻ thông báo và trạng thái đã đọc hoặc chưa đọc.
│   │   │       ├── notice_details_sheet.dart  —  Hiển thị chi tiết thông báo và nội dung liên quan.
│   │   │       └── notice_search_filters.dart  —  Dựng ô tìm kiếm và các bộ lọc hộp thư.
│   │   ├── profile/
│   │   │   ├── controllers/
│   │   │   │   └── profile_cubit.dart  —  Quản lý thông tin liên hệ và tùy chọn push.
│   │   │   ├── data/
│   │   │   │   ├── profile_avatar_storage.dart  —  Đọc, tải lên và quản lý ảnh đại diện qua Supabase Storage.
│   │   │   │   └── profile_contact_store.dart  —  Đọc, cập nhật thông tin liên hệ và hỗ trợ đổi mật khẩu.
│   │   │   ├── presentation/
│   │   │   │   ├── app_permissions_page.dart  —  Hiển thị quyền thiết bị và làm mới trạng thái khi quay lại app.
│   │   │   │   ├── profile_avatar_controller.dart  —  Điều phối tải, cập nhật và hiển thị avatar dùng chung.
│   │   │   │   ├── profile_support_page.dart  —  Dựng Trung tâm trợ giúp, điều khoản và liên hệ hỗ trợ.
│   │   │   │   └── profile_view.dart  —  Điều phối thông tin cá nhân, tùy chọn push, mật khẩu và đăng xuất.
│   │   │   └── widgets/
│   │   │       ├── edit_profile_dialog.dart  —  Dựng hộp thoại chỉnh thông tin và đổi mật khẩu.
│   │   │       └── profile_sections.dart  —  Cung cấp tiêu đề nhóm, khung và hàng thông tin của trang Cá nhân.
│   │   ├── room/
│   │   │   └── presentation/
│   │   │       └── room_list_page.dart  —  Hiển thị danh mục phòng.
│   │   ├── splash/
│   │   │   ├── presentation/
│   │   │   │   └── splash_screen.dart  —  Dựng màn khởi động và chuyển tiếp sau khi ứng dụng sẵn sàng.
│   │   │   └── widgets/
│   │   │       ├── splash_dot_wave_painter.dart  —  Vẽ sóng 15 chấm ở mỗi mép trái và phải.
│   │   │       ├── splash_lab_illustration.dart  —  Hiển thị hình UTH Lab trên màn khởi động.
│   │   │       ├── splash_lab_painter.dart  —  Vẽ và tạo chuyển động cho từng lớp của hình.
│   │   │       ├── splash_lab_sprites.dart  —  Tọa độ các lớp trong atlas.
│   │   │       ├── splash_ring_painters.dart  —  Vẽ các vòng trang trí cho màn khởi động.
│   │   │       └── splash_tile_painter.dart  —  Vẽ thanh gradient và khung chữ nhật nghiêng chuyển động ở hai cạnh màn hình.
│   │   ├── technician/
│   │   │   ├── controllers/
│   │   │   │   ├── maintenance_proposal_controller.dart  —  Quản lý tải, gửi và trạng thái đề xuất bảo trì.
│   │   │   │   ├── task_details_cubit.dart  —  Theo dõi trạng thái và khả năng cập nhật công việc.
│   │   │   │   └── technician_work_controller.dart  —  Quản lý danh sách công việc và làm mới khi tab kỹ thuật đang hiển thị.
│   │   │   ├── data/
│   │   │   │   ├── incident_queue.dart  —  Giao diện nguồn báo cáo cục bộ được tiêm trong kiểm thử.
│   │   │   │   ├── maintenance_proposal_store.dart  —  Đọc và ghi đề xuất bảo trì qua Supabase.
│   │   │   │   └── technician_incident_store.dart  —  Tải công việc, ảnh minh chứng và cập nhật tiến độ sự cố qua Supabase.
│   │   │   ├── models/
│   │   │   │   ├── maintenance_proposal.dart  —  Định nghĩa đề xuất bảo trì và trạng thái xét duyệt.
│   │   │   │   ├── task_filter.dart  —  Định nghĩa và áp dụng các bộ lọc công việc kỹ thuật.
│   │   │   │   └── technician_task.dart  —  Định nghĩa công việc và trạng thái xử lý.
│   │   │   ├── presentation/
│   │   │   │   ├── maintenance_proposals_page.dart  —  Hiển thị danh sách đề xuất và mở form tạo đề xuất.
│   │   │   │   ├── task_details_page.dart  —  Hiển thị chi tiết sự cố và thao tác nhận hoặc hoàn tất công việc.
│   │   │   │   ├── task_evidence_page.dart  —  Hiển thị ảnh minh chứng ở màn xem riêng.
│   │   │   │   ├── technician_assets_page.dart  —  Hiển thị phòng và thiết bị kỹ thuật viên phụ trách.
│   │   │   │   ├── technician_dashboard.dart  —  Dựng thống kê, lối tắt và công việc cần chú ý của kỹ thuật viên.
│   │   │   │   ├── technician_home_content.dart  —  Ghép dashboard, danh mục phụ trách và phần đề xuất bảo trì.
│   │   │   │   └── technician_work_view.dart  —  Hiển thị danh sách công việc và nhóm bộ lọc kỹ thuật.
│   │   │   └── widgets/
│   │   │       ├── maintenance_asset_field.dart  —  Dựng ô chọn phòng hoặc thiết bị trong form đề xuất.
│   │   │       ├── maintenance_proposal_card.dart  —  Hiển thị tóm tắt đề xuất và mở trang chi tiết.
│   │   │       ├── maintenance_proposal_details_sheet.dart  —  Hiển thị đầy đủ nội dung và trạng thái đề xuất đã gửi.
│   │   │       ├── maintenance_proposal_dialog.dart  —  Dựng form tạo đề xuất với tài sản và lý do bảo trì.
│   │   │       ├── task_details.dart  —  Mở màn chi tiết công việc và cung cấp nhãn trạng thái dùng chung.
│   │   │       ├── technician_asset_card.dart  —  Dựng thẻ phòng hoặc thiết bị và nhãn hoạt động, bảo trì.
│   │   │       ├── technician_attention_card.dart  —  Hiển thị công việc cần chú ý trên Trang chủ kỹ thuật viên.
│   │   │       ├── technician_page_title.dart  —  Cung cấp tiêu đề đồng bộ cho các trang kỹ thuật.
│   │   │       ├── technician_panel.dart  —  Cung cấp kiểu khung chung cho giao diện kỹ thuật.
│   │   │       ├── technician_task_card.dart  —  Hiển thị tóm tắt công việc, trạng thái và thao tác nhanh.
│   │   │       └── technician_task_overview.dart  —  Dựng phần tóm tắt vị trí, trạng thái và thông tin công việc.
│   │   └── README.md  —  Quy ước tổ chức mã theo tính năng.
│   ├── shared/
│   │   ├── images/
│   │   │   └── encode_jpeg_photo.dart  —  Đổi ảnh sang JPEG, giảm kích thước và nén trước khi tải.
│   │   ├── layouts/
│   │   │   ├── bottom_navigation_bar.dart  —  Dựng thanh điều hướng dưới dùng chung theo danh sách tab.
│   │   │   ├── header.dart  —  Dựng AppBar chính với danh tính, avatar và chuông thông báo.
│   │   │   ├── main_shell.dart  —  Điều phối các tab theo vai trò, điều hướng UTH AI và vòng đời controller.
│   │   │   └── shell_catalog_content.dart  —  Quản lý tải lại danh mục và trạng thái chờ, lỗi hoặc thử lại.
│   │   └── widgets/
│   │       ├── connection_notice_motion.dart  —  Vẽ vòng quay, robot và các dấu chấm trong thông báo kết nối.
│   │       ├── connection_status_notice.dart  —  Hiển thị thông báo mất mạng và xác nhận đồng bộ cho Lịch và Công việc.
│   │       ├── dashed_rounded_border.dart  —  Vẽ viền bo góc nét đứt dùng chung.
│   │       ├── empty_state_card.dart  —  Hiển thị khung nội dung trống và hướng dẫn.
│   │       ├── evidence_photos.dart  —  Dựng vùng hiển thị ảnh minh chứng dùng chung.
│   │       ├── pill_tabs.dart  —  Cung cấp thanh tab dạng pill dùng lại ở nhiều tính năng.
│   │       └── uth_ai_robot.dart  —  Hiển thị robot UTH AI và các biểu cảm dùng trong thông báo kết nối.
│   ├── theme/
│   │   ├── app_colors.dart  —  Tập trung các màu chủ đạo, nền, chữ và bảng màu UTH AI.
│   │   ├── app_text_sizes.dart  —  Tập trung các cỡ chữ giao diện dùng chung.
│   │   └── app_theme.dart  —  Khai báo theme Material cho màu, nút, ô nhập và thông báo.
│   └── main.dart  —  Khởi tạo app, cấu hình Supabase, theo dõi điều hướng và khôi phục phiên.
├── test/
│   ├── fixtures/  —  Dữ liệu mẫu và repository/queue/cubit mô phỏng chỉ dành cho kiểm thử.
│   ├── support/
│   │   └── widget_test_helpers.dart  —  Cung cấp tiện ích giả lập kích thước màn hình và dọn widget khi test.
│   ├── auth_widget_test.dart  —  Kiểm tra đăng nhập, khôi phục mật khẩu và đổi tài khoản trên widget.
│   ├── booking_widget_test.dart  —  Kiểm tra quy tắc đặt lịch, lịch cá nhân và các luồng UTH AI.
│   ├── incident_report_widget_test.dart  —  Kiểm tra tạo, gửi lại và xem báo cáo sự cố.
│   ├── shell_widget_test.dart  —  Kiểm tra điều hướng, thông báo, làm mới lịch và trạng thái quyền micro.
│   └── technician_widget_test.dart  —  Kiểm tra công việc, đề xuất và tra cứu UTH AI của kỹ thuật viên.
├── analysis_options.yaml  —  Khai báo quy tắc phân tích tĩnh và lint Dart.
├── devtools_options.yaml  —  Cấu hình Flutter DevTools cho dự án.
├── pubspec.lock  —  Khóa phiên bản dependencies đã resolve.
└── pubspec.yaml  —  Khai báo dependencies, assets và metadata ứng dụng.
```
