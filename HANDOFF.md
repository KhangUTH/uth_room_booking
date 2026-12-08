# Bàn giao UTH Lab

Đọc file này cùng [AGENTS.md](AGENTS.md) khi bắt đầu hoặc nối tiếp công việc ở một chat mới. Sau mỗi đầu việc hoàn tất, cập nhật mục liên quan với thay đổi, file chính, kết quả đã xác minh và việc còn chờ.

## Mobile

- **Stack đã xác minh:** Flutter, Dart, `flutter_bloc` 9.1.2, `supabase_flutter` và `http`. Đã gỡ dependency Riverpod và các provider của đợt chuyển dở. Giữ feature-first và `Navigator` + `AppRouter`. Xem [kiến trúc và danh sách thành phần](mobile/PROJECT_STRUCTURE.md#kiến-trúc-quản-lý-trạng-thái).
- **Xác thực:** `LoginBloc` điều phối đổi vai trò, sửa thông tin và gửi đăng nhập. Màn học vụ và bảng kỹ thuật dùng chung Bloc. Bộ kiểm thử riêng đạt 16/16. Dòng **Đang đăng nhập** trên cả hai màn dùng chung hiệu ứng ba chấm với hộp mất mạng qua `AnimatedStatusLabel`. Phân tích tĩnh sạch và 48/48 kiểm thử liên quan đạt, gồm ca xác minh chuyển động khi đang chờ xác thực.
- **Trang chủ và Lịch:** `BookingController` giữ đăng ký dùng chung. `ScheduleRefreshCubit` theo dõi riêng ca trống và lịch cá nhân, kể cả lỗi mạng và tải nền. Giữ phạm vi kênh Realtime theo tài khoản hoặc ngày và loại tài nguyên. Widget test xác minh lối tắt Lịch của tôi khi danh mục đang tải, giữ dữ liệu lúc ngoại tuyến và đồng bộ bù khi trở lại tiền cảnh.
- **Báo cáo và thông báo:** Các Cubit theo dõi gửi, tải ảnh, lịch sử và hủy báo cáo, giữ mã gửi với nội dung chưa đổi. `NoticeStore` phát trạng thái cho hộp thư và AppBar. Đã thêm widget test giả lập chạm push Android, xác nhận route mở đúng bản ghi theo ID. Lượt kiểm thử riêng cho lịch, shell, báo cáo và tra cứu hoạt động đạt 36/36 trước lượt toàn bộ.
- **Hồ sơ, kỹ thuật và danh mục:** Các Cubit phụ trách ảnh đại diện, liên hệ, tùy chọn push, tải danh mục, công việc và đề xuất bảo trì. Giữ các store và hợp đồng Supabase hiện có.
- **Kiểm tra cuối 08/12/2026:** `flutter analyze --no-pub` sạch, `flutter test --no-pub` đạt 91/91 và `git diff --check` sạch. Trên thiết bị Android đã build và cài APK debug, bài tích hợp qua ba vai trò mô phỏng đạt, gồm bước hỏi lịch trong UTH AI. Bốn bài tích hợp cần Supabase hoặc Gemini bị bỏ qua vì thiếu cấu hình thử nghiệm. Chưa xác minh push FCM thực tế hoặc Realtime với đơn Supabase thử nghiệm.
- **Hộp kết nối dùng chung:** `AppConnectionCubit` đọc trạng thái mạng và `AppConnectionNotice` đặt một hộp nổi trên Navigator. Chuyển tab hoặc mở route chỉ đổi nội dung phía dưới hộp. Lịch và Công việc giữ dữ liệu cũ, dùng nút thử lại trong màn nếu thiết bị online mà truy vấn vẫn lỗi. Form Báo cáo dùng cùng trạng thái để khóa gửi khi ngoại tuyến. Ca hồi quy mô phỏng mất mạng, kết nối lại trong Báo cáo, quay sang Lịch khi còn lỗi cũ và mở route Danh sách phòng. `flutter analyze --no-pub` sạch và `flutter test --no-pub` đạt 92/92. Ca kết nối dùng kênh Android giả lập trong widget test, chưa thử bật/tắt mạng trên điện thoại thật ở lượt này. Hộp mất mạng dùng nút × ở góc trên bên phải và giữ nút **Thử lại ngay**. Ca hồi quy xác minh × đóng hộp, màn phía dưới vẫn mở và hộp kết nối lại tự tắt. Phân tích tĩnh sạch và 32/32 kiểm thử liên quan đạt.
- **Màn khởi động:** Giữ hình isometric UTH Lab từ HTML, đã bỏ dấu tích xanh. `SplashLabIllustration` nạp atlas PNG 15 lớp, còn `SplashLabPainter` tính nhấp nhô, vẫy tay, chớp mắt, lấp lánh và tín hiệu theo thời gian mỗi khung Flutter. Đã bỏ bản WebP tuần tự 2,2 MB và giữ khung hình cố định. Atlas khoảng 59 KB, ảnh tĩnh dùng lúc nạp hoặc khi hệ thống yêu cầu giảm chuyển động. Đã xem bốn khung Flutter kết xuất, `flutter analyze --no-pub` sạch và 17/17 test xác thực đạt, gồm ca xác minh thời gian chuyển động và kích thước khung ổn định. Chưa đo hiệu năng trên điện thoại thật. Robot chớp mắt rõ vào khoảng 0,8 và 2,4 giây sau khi bắt đầu hoạt ảnh. Dây mũ đung đưa khoảng 21° mỗi bên. Kiểm thử điểm ảnh so sánh mắt mở với hai lần chớp và xác minh dây mũ dịch chuyển về hai phía. `flutter analyze --no-pub` sạch, 17/17 test đạt.
- **Việc còn chờ xác minh:** Chạy các ca live trong [hướng dẫn kiểm thử tích hợp](mobile/integration_test/README.md) khi có tài khoản, dữ liệu và project thử nghiệm phù hợp.

## Web admin và Supabase

- Mã web ở `web/admin/`. Cấu hình, migrations và Edge Functions dùng chung nằm ở `supabase/`. Khi tiếp tục, ghi mốc đã xác minh và việc còn chờ vào mục này.

## UTH AI

- **Chuyển sang Cubit:** `ChatController` giữ hội thoại theo phiên của `MainShell`. `ChatScreen` dùng `BlocBuilder`, còn bản nháp ảnh và tin trích dẫn thuộc widget. Giữ cơ chế hủy phản hồi, lưu lịch sử và các test trước đó. Đợt kiểm tra chung chat, tra ca trống, đặt lịch, shell và kỹ thuật đạt 60/60.

- Mã Flutter ở `mobile/lib/features/ai_chat/`. Edge Function xử lý câu hỏi công khai về UTH ở `supabase/functions/classify-uth-chat/`. Bộ test bao phủ gửi và dừng câu hỏi, bỏ phản hồi đến muộn, mở lại lịch sử, tra ca trống và chuyển bản nháp sang báo cáo.

- **Sửa bốn điểm rà soát mobile 08/12/2026:** `account_roles_test.dart` yêu cầu đúng số Văn thư và URL trang liên hệ UTH trong phản hồi công khai. `ChatHistoryStore` lưu các trang đã tải và các lượt trên thiết bị trong bộ nhớ đệm bảo mật theo tài khoản để mở lại khi mất mạng. `ChatController` yêu cầu chọn lại ảnh khi thử lại lượt đã mất ảnh. `ChatInputBar` ẩn nút ảnh cho kỹ thuật viên, còn tra cứu công việc nhận câu hỏi văn bản và giọng nói. Đã định dạng Dart, `flutter analyze --no-pub` sạch và `flutter test --no-pub` đạt 92/92. Trên Android, bài tích hợp ba vai trò mô phỏng đạt. Bốn ca live được bỏ qua, gồm ca Gemini do thiếu cấu hình tài khoản sinh viên và Supabase thử nghiệm.

- **Mở rộng kiểm thử UTH AI 08/12/2026:** `account_roles_test.dart` chấm sáu lượt hỏi, gồm bốn câu công khai có dữ kiện và nguồn UTH cụ thể, một câu tra lịch và một câu hỏi nối tiếp về ca. Kết quả ghi từng câu sai cùng phản hồi và nguồn nhận được. Ba ca dữ liệu giả lập trong `gemini_chat_repository_test.dart` phát hiện cách hỏi “Lịch ngày 12/03/2030 của mình thế nào?” bị bỏ qua. Đã cập nhật bộ nhận diện lịch cá nhân trong `ChatMessage`. Định dạng Dart xong, `flutter analyze --no-pub` sạch, `flutter test --no-pub` đạt 95/95. Chưa chạy bộ câu hỏi với Gemini thật vì thiếu cấu hình Supabase và tài khoản sinh viên thử nghiệm.

- **Chuẩn bị dữ liệu Gemini:** Tạo sinh viên hoạt động trong project Supabase thử nghiệm và đặt ca 2 cùng ca 3 bằng app, vào ngày chạy cộng bốn ngày theo giờ Việt Nam. Kiểm tra cả hai đơn ở Lịch → Của tôi. App dùng `SUPABASE_URL` và `SUPABASE_PUBLISHABLE_KEY` khi chuẩn bị dữ liệu, còn bài tích hợp dùng các biến `TEST_*` trong file JSON ngoài repo. Đã đối chiếu mã đăng nhập, giờ ca và ngày test. Chưa tạo tài khoản hoặc đơn trên Supabase trong lượt hướng dẫn.

- **Giao diện ảnh đính kèm UTH AI:** `ChatInputBar` hiển thị ảnh nháp trong thẻ bo góc dùng màu ô nhập, với ảnh xem trước 52 × 52 và nút gỡ có nhãn. Đã định dạng Dart, `flutter analyze --no-pub` sạch và 39 kiểm thử liên quan đạt, gồm ca kiểm tra ô chat rộng 320 và thao tác gỡ ảnh. Chưa xem giao diện mới trên điện thoại thật.

- **Giới thiệu UTH Lab trong chat:** `LabHelpChatRepository` giải thích UTH Lab là gì rồi đưa sáu nhóm chức năng theo vai trò. `ChatReplyText` dùng một khung với các biểu tượng tròn nối dọc và mô tả ngắn theo mẫu. Khung hiện dần và trượt nhẹ khi xuất hiện, tôn trọng cài đặt giảm chuyển động. Đã định dạng Dart, `flutter analyze --no-pub` sạch và 35 kiểm thử liên quan đạt, gồm bố cục rộng 320 và hiệu ứng xuất hiện. Chưa xem bản mới trên điện thoại thật.

- **Nhận diện yêu cầu hướng dẫn UTH Lab:** `LabHelpChatRepository` nhận câu “bạn hướng dẫn cách sử dụng uth lab” và các biến thể có dấu, không dấu để mở phần giới thiệu có thẻ theo vai trò. Yêu cầu gắn với thao tác cụ thể giữ luồng hướng dẫn riêng. Đã định dạng Dart, phân tích tĩnh sạch và 35 kiểm thử liên quan đạt. Chưa cài bản sửa này lên điện thoại.

- **Chọn và xóa trong Lịch sử trò chuyện:** `ChatHistorySheet` đặt biểu tượng chọn tất cả và thùng rác cạnh tiêu đề. Nhấn giữ một cuộc để chọn rồi chạm thêm các cuộc khác. Sau xác nhận, `ChatController` xóa đúng các cuộc đã chọn hoặc toàn bộ lịch sử nếu dùng chọn tất cả. Đã định dạng Dart, phân tích tĩnh sạch và 42 kiểm thử liên quan đạt, gồm xóa riêng một cuộc, giữ cuộc đang mở và xác nhận xóa tất cả. Chưa kiểm tra xóa chọn lọc với Supabase thật.

- **Biểu tượng chọn tất cả UTH AI:** `ChatHistorySheet` dùng ba ô xếp lớp có dấu tick theo mẫu và màu `AppColors.chatPrimary`. Đã định dạng Dart, phân tích tĩnh sạch và 9 kiểm thử trong `booking_widget_test.dart` đạt. Chưa xem biểu tượng trên điện thoại thật.

## Tài liệu bàn giao

- **07/12/2026:** Tạo `HANDOFF.md` và thêm quy tắc đọc, cập nhật bàn giao sau mỗi đầu việc vào `AGENTS.md`. Khi nâng cấp xong và đã xác minh, cập nhật cả stack và quy ước liên quan trong `AGENTS.md`.
- **07/12/2026:** Ghi quyết định dừng đợt chuyển Riverpod và chọn BLoC/Cubit cho state nghiệp vụ mobile. Lượt này chỉ cập nhật tài liệu.

- **08/12/2026:** Hoàn thành đợt chuyển BLoC/Cubit, cập nhật `AGENTS.md` và tài liệu kiến trúc để dùng cho báo cáo.
- **08/12/2026:** Đối chiếu mục 3.3.1 của báo cáo Word với `mobile/PROJECT_STRUCTURE.md`, `AppRouter`, `MainShell`, `mobile/pubspec.yaml` và `web/admin/package.json`. Bản viết lại mô tả feature-first theo thư mục thực tế, phân biệt cơ sở dữ liệu do Supabase vận hành với mã backend trong repo, và ghi rõ các tab chính dùng `IndexedStack`. Lượt này rà tài liệu và mã nguồn, chưa chạy lại kiểm thử ứng dụng.
