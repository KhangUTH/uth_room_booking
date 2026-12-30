# AGENTS.md

## 1. Phạm vi, stack và ngoại lệ

- Quy tắc Flutter áp dụng cho `mobile/`. Dự án dùng Flutter và Dart (null safety); xem `mobile/pubspec.yaml` cho ràng buộc SDK và dependencies thực tế.
- Backend chính là Supabase (`supabase_flutter`, và `http` cho yêu cầu HTTP riêng). Thư mục `supabase/` ở gốc repo là phần dùng chung: không sửa schema, RLS hoặc Edge Function trừ khi yêu cầu nêu rõ.
- UTH AI ưu tiên xử lý cục bộ câu đơn. ChatPlan chuyển câu phức tạp sang Function Calling trước khi tra cứu. Giữ tương thích bản cũ, kiểm tra toàn bộ planVersion 2 trước khi chạy tối đa hai lệnh đọc (lịch rồi tìm tài sản cùng ngày). Giới hạn scope size cho sửa sĩ số, availability cho tìm tài sản, kiểm tra ở cả hai phía. Khôi phục sĩ số từ ngữ cảnh trên máy. Gợi ý sau tra cứu ghép tạo tại máy, giữ summary_v1 cho bản cũ chỉ dùng số lượng và loại tài sản. Giữ đồng bộ hợp đồng `tools_v1` trong `classify-uth-chat/chat-tools.ts` và `ai_chat/data/chat_tool_call.dart`, kiểm tra vai trò và tham số ở cả hai phía. Dùng repository của phiên để đọc dữ liệu. Luồng thông tin trường vẫn dùng nguồn công khai riêng.
- Firebase trên Android chỉ phục vụ thông báo/push (`MainActivity.kt`, `google-services.json`). Chỉ sửa mã hoặc cấu hình native trong `android/`, `ios/` khi yêu cầu bao gồm phần đó.
- State nghiệp vụ dùng `flutter_bloc`. Điều hướng dùng `Navigator`, `MaterialApp.onGenerateRoute` và `AppRouter`.
  - Dùng `Bloc` cho luồng có nhiều loại sự kiện cần điều phối hoặc kiểm soát thứ tự. Dùng `Cubit` cho luồng thao tác trực tiếp với trạng thái quan sát được.
  - Giữ focus, controller nhập liệu, animation, bản nháp và lựa chọn hiển thị cục bộ trong widget. Đặt Bloc/Cubit, event, state ưu tiên trong `controllers/` của tính năng; tái sử dụng store/repository; đóng Bloc/Cubit, subscription và timer tại nơi sở hữu (route con mượn instance phiên không tự đóng).
- Ngoại lệ kiến trúc hiện tại (không tự dời file hoặc refactor sang Cubit nếu không được yêu cầu):
  - `ProfileAvatarController` nằm tại `mobile/lib/features/profile/presentation/profile_avatar_controller.dart`.
  - `NoticeStore` giữ dạng store phát snapshot trong `mobile/lib/features/notifications/data/notice_store.dart`.
- Dữ liệu mẫu, mock và fake phục vụ kiểm thử nằm trong `mobile/test/fixtures/` và được truyền tường minh qua dependency injection. App chính dùng repository/store Supabase, kể cả route danh sách `room/` và `equipment/`.

## 2. Tổ chức mã và tài liệu tra cứu

- `mobile/lib/features/<tính_năng>/`: `presentation/` (bố cục màn hình, điều hướng, trạng thái cục bộ), `widgets/` (form, danh sách, thẻ, hộp thoại, bottom sheet), `controllers/` hoặc `models/` (quy tắc nghiệp vụ phù hợp), `data/` (store, repository, truy cập backend). Chỉ thêm `domain/` khi nghiệp vụ phức tạp cần tách hoặc tái sử dụng.
- `mobile/lib/core/`: router, kết nối nền tảng, mạng và tiện ích chung. `mobile/lib/shared/`: widget và layout dùng ở nhiều tính năng. `mobile/lib/theme/`: màu, cỡ chữ và theme.
- **Đọc tài liệu có điều kiện (không đọc thừa khi đã biết rõ file cần sửa):**
  - Chỉ đọc [mobile/lib/features/README.md](mobile/lib/features/README.md) khi tạo tính năng mới hoặc chưa rõ nơi đặt file.
  - Chỉ tra [mobile/PROJECT_STRUCTURE.md](mobile/PROJECT_STRUCTURE.md) khi chưa biết file phụ trách hoặc cần đối chiếu kiến trúc.
  - Chỉ đọc [mobile/lib/features/ai_chat/README.md](mobile/lib/features/ai_chat/README.md) khi sửa UTH AI, nhập giọng nói, lịch sử chat hoặc Edge Function `classify-uth-chat`.
  - Chỉ đọc đúng mục liên quan trong [docs/specs/mobile_behavior.md](docs/specs/mobile_behavior.md) khi sửa Lịch/Realtime, mạng/offline, Báo cáo sự cố, Kỹ thuật, Splash hoặc cần tra widget đặc thù.

## 3. Quy tắc Flutter và Dart

- Dùng `const` khi phù hợp; tách bố cục thành widget riêng khi giúp dễ đọc, tái sử dụng hoặc cô lập phần rebuild. Không gọi mạng hoặc xử lý nghiệp vụ trong `build()`.
- Ưu tiên model bất biến bằng kiểu Dart sẵn có. Với dữ liệu bất đồng bộ, xử lý đủ trạng thái đang tải, có dữ liệu, trống và lỗi; giữ dữ liệu đã tải khi làm mới thất bại nếu luồng hiện tại hỗ trợ.
- File dùng `snake_case.dart`, lớp dùng `UpperCamelCase`. Theo quy ước import của module hiện có; dùng đầy đủ `package:uth_room_booking/...` khi import từ `test/`, `integration_test/` hoặc qua nhiều cấp thư mục.
- Tái sử dụng nhãn, formatter, hàm, widget, controller và thông báo dùng chung; gom chuỗi lặp lại ở nơi phù hợp.

## 4. Tiết kiệm token, phạm vi sửa và kiểm tra

- Không quét toàn repo; bỏ qua `pubspec.lock`, `build/`, `.dart_tool/`, `assets/`, `*.g.dart` và `*.freezed.dart` trừ khi tác vụ liên quan trực tiếp.
- Bám sát phạm vi yêu cầu; không refactor ngoài phạm vi, không tự sửa file ngoài danh sách. Chỉ tách file khi có trách nhiệm rõ ràng và cập nhật nơi gọi, bỏ mã cũ đã thay thế. Giữ nguyên tính năng đang phát triển trừ khi người dùng yêu cầu xóa.
- Trao đổi với người dùng trước khi thêm dependency trực tiếp vào `pubspec.yaml`.
- Nếu sửa nguồn có file sinh tự động (`*.g.dart`, `*.freezed.dart`), không tự chạy `build_runner` trừ khi được yêu cầu — nhắc người dùng tự chạy. Không tự chạy `integration_test/` (có gọi Supabase thử nghiệm) trừ khi được yêu cầu.
- Từ thư mục `mobile/`, ưu tiên chạy `dart format <các file Dart đã sửa>`, `flutter analyze <file/thư mục đã sửa>` và `flutter test <các file test liên quan>`. Chỉ chạy `flutter analyze` toàn dự án khi thay đổi diện rộng.
- Xem lại diff trước khi xong để loại mã trùng, import dư, helper/trạng thái thừa.
- **Định dạng phản hồi gọn:** chỉ nêu file đã sửa, tóm tắt thay đổi tối đa 5 gạch đầu dòng, kết quả kiểm tra (nếu lỗi chỉ trích dòng lỗi chính) và phần chưa xác minh. Không in lại toàn bộ file code.

## 5. Bàn giao công việc

- Áp dụng cho toàn repo. Khi bắt đầu hoặc nối tiếp việc (nhất là khi đổi thread), đọc [HANDOFF.md](HANDOFF.md) và đối chiếu với mã hiện tại.
- Sau mỗi đầu việc hoàn tất, cập nhật `HANDOFF.md` trước khi báo xong (phần đã làm, file chính, kết quả test thực tế, bước tiếp theo hoặc phần còn chờ). Ghi đè mục đang mở nếu nối tiếp cùng đầu việc và giữ phần task hiện tại gọn (tối đa khoảng 30–40 dòng).
- Chỉ cập nhật `mobile/PROJECT_STRUCTURE.md` khi thêm, xóa, đổi tên hoặc di chuyển file.
- Sau khi hoàn tất và xác minh một đợt nâng cấp stack hoặc kiến trúc, cập nhật `AGENTS.md` theo trạng thái thực tế trong cùng đợt (nếu chuyển từng phần, ghi rõ phần đã chuyển và quy ước cho phần còn lại).
