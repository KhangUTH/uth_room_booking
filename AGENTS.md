# AGENTS.md

## 1. Phạm vi và stack mobile

- Các quy tắc Flutter bên dưới áp dụng cho `mobile/`. Trước khi sửa, đọc mã hiện có và [cấu trúc các tính năng](mobile/lib/features/README.md). Xem [cây thư mục mobile](mobile/PROJECT_STRUCTURE.md) khi cần tìm file phụ trách.
- Dự án dùng Flutter và Dart với null safety. Xem `mobile/pubspec.yaml` để biết ràng buộc SDK và dependencies thực tế. Truy cập backend qua `supabase_flutter` và dùng `http` cho các yêu cầu HTTP riêng.
- State nghiệp vụ dùng `flutter_bloc`. Điều hướng dùng `Navigator`, `MaterialApp.onGenerateRoute` và `AppRouter`. Xem [kiến trúc mobile](mobile/PROJECT_STRUCTURE.md#kiến-trúc-quản-lý-trạng-thái) và [kết quả kiểm thử](HANDOFF.md).
- Dùng Bloc cho luồng có nhiều loại sự kiện cần điều phối hoặc kiểm soát thứ tự. Dùng Cubit cho luồng có thao tác trực tiếp và trạng thái quan sát được. Giữ focus, controller nhập liệu, animation, bản nháp và lựa chọn hiển thị cục bộ trong widget khi phù hợp.
- Đặt Bloc/Cubit, event và state trong tính năng phụ trách, ưu tiên `controllers/`. Tái sử dụng store/repository, phát trạng thái từ lớp nghiệp vụ và xử lý điều hướng hoặc thông báo trong widget. Đóng Bloc/Cubit, subscription và timer tại nơi sở hữu. Khi một route dùng lại instance thuộc phiên, nơi sở hữu phiên vẫn chịu trách nhiệm đóng instance.

## 2. Tổ chức mã theo tính năng

- `mobile/lib/features/<tính_năng>/` chứa mã của tính năng. `presentation/` phụ trách bố cục màn hình, điều hướng và trạng thái cục bộ. `widgets/` chứa form, danh sách, thẻ, hộp thoại và bottom sheet. `controllers/` hoặc `models/` giữ quy tắc nghiệp vụ phù hợp. `data/` chứa store, repository, truy cập backend và dữ liệu mẫu.
- `mobile/lib/core/` chứa router, kết nối nền tảng, mạng và tiện ích dùng chung. `mobile/lib/shared/` chứa widget và layout thực sự dùng ở nhiều tính năng. `mobile/lib/theme/` tập trung màu, cỡ chữ và theme.
- Dùng các thư mục và lớp sẵn có. Chỉ thêm lớp `domain/` khi một tính năng có nghiệp vụ phức tạp cần tách hoặc tái sử dụng.
- Bám sát phạm vi yêu cầu. Tái sử dụng hàm, widget, controller và lớp dữ liệu hiện có. Chỉ tách file khi có trách nhiệm rõ ràng và nơi sử dụng. Khi tách, cập nhật các nơi gọi và bỏ cách triển khai cũ đã được thay thế. Giữ các tính năng đang phát triển trừ khi người dùng yêu cầu xóa.

## 3. Quy tắc Flutter và Dart

- Dùng `const` khi phù hợp. Tách bố cục thành widget riêng khi giúp dễ đọc, tái sử dụng hoặc cô lập phần cần cập nhật. Đặt việc gọi mạng và xử lý nghiệp vụ ngoài `build()`.
- Ưu tiên model bất biến bằng các kiểu Dart sẵn có. Với dữ liệu bất đồng bộ, xử lý các trạng thái đang tải, có dữ liệu, trống và lỗi khi phù hợp. Giữ dữ liệu đã tải khi làm mới thất bại nếu luồng hiện tại hỗ trợ.
- Dùng `snake_case.dart` cho file và `UpperCamelCase` cho lớp. Theo quy ước import của module hiện có. Ưu tiên `package:uth_room_booking/...` khi đường dẫn tương đối qua nhiều cấp.
- Tái sử dụng nhãn, formatter và thông báo dùng chung. Gom chuỗi lặp lại ở nơi phù hợp để dễ cập nhật hoặc bản địa hóa. Khi tính năng đã có cơ chế bản địa hóa, thêm chuỗi theo cơ chế đó.

## 4. Phạm vi thay đổi và kiểm tra

- Trao đổi với người dùng trước khi thêm dependency trực tiếp vào `pubspec.yaml`. Chỉ sửa cấu hình hoặc mã native trong `android/`, `ios/` khi yêu cầu bao gồm phần đó.
- Khi gặp file sinh tự động như `*.g.dart` hoặc `*.freezed.dart`, sửa nguồn rồi dùng lệnh sinh mã của tính năng nếu công cụ đã được cấu hình.
- Từ thư mục `mobile/`, chạy `dart format <các file Dart đã sửa>`, `flutter analyze` và `flutter test <các file test liên quan>` khi thay đổi mã Flutter.
- Trước khi hoàn tất, xem lại diff để phát hiện mã trùng, import dư, helper hoặc trạng thái không dùng và thay đổi ngoài phạm vi. Báo rõ các kiểm tra đã chạy và phần còn chưa xác minh.

## 5. Bàn giao công việc

- Áp dụng cho toàn bộ repo. Khi bắt đầu hoặc nối tiếp công việc, đọc [HANDOFF.md](HANDOFF.md) và đối chiếu với mã hiện tại, nhất là khi đổi chat.
- Sau mỗi đầu việc hoàn tất, cập nhật `HANDOFF.md` trước khi báo xong. Ghi ngắn gọn phần đã làm, file chính, kết quả kiểm thử thực tế và bước tiếp theo hoặc phần còn chờ. Khi tiếp nối cùng một đầu việc, cập nhật mục hiện có để tránh lặp.
- Sau khi hoàn tất và xác minh một đợt nâng cấp stack hoặc kiến trúc, cập nhật `AGENTS.md` theo trạng thái thực tế trong cùng đợt thay đổi. Nếu chuyển từng luồng, ghi rõ phần đã chuyển và quy ước đang áp dụng cho phần còn lại.
