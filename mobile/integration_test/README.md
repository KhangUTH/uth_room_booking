# Kiểm thử tích hợp và kiểm thử hệ thống UTH Lab

## Chạy trên điện thoại Android

Kết nối điện thoại, bật gỡ lỗi USB rồi chạy từ thư mục `mobile/`:

```powershell
flutter pub get
flutter devices
flutter test integration_test/account_roles_test.dart -d <device-id>
```

Bài đầu dùng tài khoản mô phỏng để kiểm tra điều hướng trên thiết bị. Test
lần lượt đăng nhập Sinh viên, Giảng viên và Nhân viên kỹ thuật, mở các tab
đúng vai trò rồi đăng xuất trước khi đổi tài khoản.

## Kiểm tra với Supabase thử nghiệm

Xem [bộ câu hỏi kiểm thử UTH AI](UTH_AI_TEST_CASES.md) để chuẩn bị dữ liệu,
chấm theo từng vai trò và ghi lại câu trả lời hoặc nguồn sai.

Chuẩn bị một project Supabase thử nghiệm đã có schema, dữ liệu danh mục, Edge
Function `sign-in-by-code` nếu dùng mã và ba tài khoản có hồ sơ đúng vai trò.
Tạo một file JSON ngoài repo chứa các biến sau:

- `TEST_SUPABASE_URL` và `TEST_SUPABASE_PUBLISHABLE_KEY`
- `TEST_STUDENT_LOGIN` và `TEST_STUDENT_PASSWORD`
- `TEST_TEACHER_LOGIN` và `TEST_TEACHER_PASSWORD`
- `TEST_TECHNICIAN_LOGIN` và `TEST_TECHNICIAN_PASSWORD`

Chạy lệnh này với đường dẫn đến file và ID điện thoại của bạn:

```powershell
flutter test integration_test/account_roles_test.dart -d <device-id> --dart-define-from-file="D:/duong-dan/uth-test.json"
```

Khi thiếu biến, bài Supabase sẽ được bỏ qua. Chỉ dùng tài khoản thử vì
giá trị `dart-define` được nhúng vào bản build kiểm thử. Bài này kiểm tra
đăng nhập và mở tab, chưa tạo hoặc hủy đơn, gửi báo cáo, gửi OTP hay push.

Bộ kiểm thử cũng có ca UTH AI chỉ đọc dữ liệu. Khi có URL, khóa công khai và
tài khoản sinh viên kiểm thử, ca này mở chat thật và dừng một lượt gọi. Sau đó
kiểm tra nội dung và nguồn UTH cho bốn câu về số Văn thư, địa chỉ cơ sở 3,
giảng đường ở cơ sở vừa hỏi và mã xét tuyển của chương trình CNTT bằng tiếng
Anh. Hai câu tra lịch yêu cầu có ca 2 và ca 3 ở ngày chạy cộng bốn ngày theo
giờ Việt Nam, sau đó hỏi tiếp để kiểm tra chỉ còn ca 2. Hãy chuẩn bị hai ca
đó cho sinh viên thử nghiệm trước khi chạy. Kết quả lỗi
ghi lại câu hỏi, phản hồi và nguồn để đối chiếu. Project thử
nghiệm cần triển khai `classify-uth-chat`, cấu hình khóa Gemini và có dữ liệu
đăng nhập hợp lệ. Thao tác giữ micro và chất lượng nhận dạng tiếng Việt được
kiểm tra thủ công trên thiết bị bằng câu “Lịch của mình thứ Sáu tuần sau có gì?”.

### Tự động kiểm tra duyệt và từ chối lịch

Trên project thử nghiệm, chuẩn bị hai đơn **Chờ duyệt** thuộc sinh viên kiểm thử, với ca tương lai và tài sản đang hoạt động. Nên dùng tài khoản có ít đơn để hai thẻ dễ xuất hiện trong danh sách. Thêm vào file JSON thử nghiệm:

- `TEST_ALLOW_WRITES` với giá trị `"true"`
- `TEST_ADMIN_EMAIL` và `TEST_ADMIN_PASSWORD`
- `TEST_APPROVE_BOOKING_ID` và `TEST_REJECT_BOOKING_ID` là hai UUID khác nhau

Chạy lại lệnh kiểm thử trên. App giữ màn **Lịch → Của tôi** mở, còn tài khoản admin gọi cùng RPC với web. Bài kiểm thử chờ đúng thẻ đổi trạng thái mà không kéo làm mới. Hai đơn đổi trạng thái thật, vì vậy cần chuẩn bị đơn mới cho lần chạy sau.

### Kiểm tra Realtime theo ngày, tài nguyên và tài khoản

Ca này dùng sinh viên là chủ đơn và giảng viên là người quan sát. Chuẩn bị
một đơn **Chờ duyệt** khác hai đơn duyệt/từ chối, thuộc sinh viên thử nghiệm,
và thêm `TEST_CANCEL_BOOKING_ID` vào cùng file cấu hình. Dùng một ca riêng
trên Supabase thử nghiệm để các lượt chạy không ảnh hưởng lẫn nhau.

```powershell
flutter test integration_test/booking_realtime_test.dart -d <device-id> --dart-define-from-file="D:/duong-dan/uth-test.json"
```

Bài kiểm thử xác nhận các kênh cần thiết đã kết nối trước khi sinh viên hủy
đơn. Chủ đơn và người xem đúng ngày, đúng loại tài nguyên phải nhận sự kiện.
Kênh khác ngày, khác loại và kênh đơn của giảng viên phải yên. Giảng viên
cũng phải bị từ chối khi tham gia kênh riêng của sinh viên. Sau sự kiện,
API lịch trống phải trả lại ca vừa giải phóng. Lỗi đăng ký kênh, thiếu
sự kiện, nhận nhầm kênh và dữ liệu ca sai có thông báo riêng. Ca này đổi
trạng thái đơn thành **Đã hủy**, nên mỗi lần chạy cần đơn mới.
Chạy một lượt với đơn phòng máy và một lượt với đơn thiết bị để phủ cả hai nhánh.

## Kiểm thử hệ thống khi nối web quản trị

Chạy các ca dưới đây trên môi trường thử nghiệm chung cho mobile và web.
Chuẩn bị tài khoản Sinh viên, Giảng viên, Nhân viên kỹ thuật và Quản trị viên
web, một phòng máy, một thiết bị đang hoạt động và các ca trống. Kết quả
trong bảng là tiêu chí kiểm thử sau khi triển khai web.

| Ca kiểm thử | Thao tác | Kết quả mong đợi |
|---|---|---|
| Duyệt phòng máy | Sinh viên đăng ký phòng cho nhóm từ 10 người. Quản trị viên mở đơn trên web và duyệt. Sinh viên giữ **Lịch → Của tôi** mở. | Cùng một đơn tự chuyển từ **Chờ duyệt** sang **Đã duyệt**. Người gửi nhận thông báo và mở được chi tiết đăng ký. |
| Từ chối đăng ký thiết bị | Giảng viên đăng ký sử dụng thiết bị. Quản trị viên từ chối trên web. Kiểm tra **Của tôi** và thử đặt lại ca bằng tài khoản khác. | Đơn hiện **Từ chối**. Ca được giải phóng và tài khoản đủ điều kiện có thể đăng ký lại. |
| Duyệt phòng cho lớp học phần | Giảng viên đặt phòng máy và chọn lớp học phần. Quản trị viên kiểm tra rồi duyệt trên web. | Mã lớp, phòng, ngày và ca khớp giữa đơn trên web và chi tiết trên app. |
| Hủy khi đơn đang chờ duyệt | Quản trị viên mở đơn trên web. Người gửi hủy đơn từ mobile. Quản trị viên thử duyệt đơn đang mở mà chưa tải lại. | Hệ thống giữ trạng thái **Đã hủy**, từ chối thao tác duyệt trên dữ liệu cũ và giải phóng ca. |
| Đặt trùng tài sản và ca | Hai tài khoản đồng thời gửi yêu cầu cho cùng phòng hoặc cùng thiết bị trong cùng ca. | Chỉ một đơn giữ được ca. App còn lại báo ca đã bị giữ sau khi dữ liệu cập nhật. |
| Phân quyền duyệt | Dùng phiên Sinh viên, Giảng viên hoặc Nhân viên kỹ thuật gọi thao tác duyệt qua API của hệ thống thử nghiệm. | Backend từ chối và trạng thái đơn giữ nguyên. Tài khoản Quản trị viên được cấp quyền có thể duyệt. |
| Báo cáo sự cố | Sinh viên hoặc giảng viên gửi báo cáo. Kỹ thuật viên nhận việc rồi hoàn tất. Người gửi mở từng thông báo. | Kỹ thuật viên nhận trực tiếp và người gửi mở đúng báo cáo, kể cả khi có báo cáo trùng tiêu đề. Luồng này không cần quản trị viên duyệt. |
| Đề xuất bảo trì | Kỹ thuật viên gửi đề xuất từ mobile. Quản trị viên duyệt hoặc từ chối trên web. Kỹ thuật viên kiểm tra chuông và chạm thông báo. | Web nhận đề xuất, mobile cập nhật trạng thái, và thông báo mở đúng chi tiết. Duyệt đề xuất chỉ đổi trạng thái của đề xuất. |

Với ca có thông báo, thử thêm hai lượt trên Android. Khi bật **Nhận thông
báo** và đưa app xuống nền, thiết bị nhận push. Khi tắt, kết quả vẫn có
trong hộp thư và thiết bị không nhận push mới.

### Khoanh vùng lỗi trên thiết bị

| Ca bổ sung | Thao tác và kết quả cần thấy | Khoanh vùng khi sai |
| --- | --- | --- |
| Mất mạng khi đang xem Lịch | Tải Lịch trên máy B rồi tắt mạng. Máy A hủy một đơn chờ duyệt đúng ngày và loại B đang xem. B vẫn thấy ảnh chụp dữ liệu cũ, bật mạng lại thì ca được giải phóng mà không kéo làm mới. | Mất danh sách ngay khi tắt mạng thì kiểm tra dữ liệu đã tải của màn. Có mạng lại mà API đã đúng nhưng màn vẫn cũ thì kiểm tra kết nối lại và đồng bộ bù. |
| Đổi ngày hoặc tab khi mạng chậm | Mở phòng máy ngày A, chuyển ngay sang thiết bị ngày B rồi sang **Của tôi**. Giữ nguyên màn cho các yêu cầu cũ trả về. | Kết quả ngày A hoặc phòng máy xuất hiện ở lựa chọn mới thì kiểm tra việc bỏ qua phản hồi của lượt tải cũ. |
| Đơn đổi trạng thái khi app ở nền | Mở **Của tôi** trên Android rồi đưa app xuống nền. Admin duyệt đơn. Trở lại app bằng thông báo và kiểm tra đúng thẻ, sau đó thử lại khi tắt **Nhận thông báo**. | Web đã đổi trạng thái nhưng **Của tôi** còn cũ thì kiểm tra đồng bộ khi trở về. Có thông báo trong hộp thư nhưng thiếu push khi đã bật thì kiểm tra quyền hệ thống và đường gửi push. Bấm push ra sai đơn thì kiểm tra điều hướng theo ID. |
| Phục hồi sau lỗi gửi báo cáo có ảnh | Chọn một ảnh, ngắt mạng trong lúc gửi, khôi phục mạng rồi thử lại. Kiểm tra chỉ có một báo cáo thành công và ảnh mở được trên web. | Thiếu ảnh thì kiểm tra upload và Storage. Báo cáo lặp thì kiểm tra ID lần gửi và xử lý khi người dùng thử lại. |
| UTH AI giữ đúng chủ đề và ngày | Hỏi lịch ngày mai rồi hỏi “còn ngày mốt?”. Sau đó hỏi về thiết bị IoT trong ngành CNTT UTH. Trợ lý phải giữ mốc ngày ở câu nối tiếp và chuyển sang thông tin đào tạo ở câu sau. | Sai ngày thì kiểm tra bộ đọc ngày và ngữ cảnh lịch. Trả hướng dẫn đăng ký thiết bị cho câu CNTT thì kiểm tra phân loại câu hỏi công khai. |
| Nhiều phiên mở Lịch cùng giờ | Trên môi trường thử nghiệm, chia phiên xem các ngày và loại tài nguyên khác nhau, sau đó cho nhiều phiên cùng xem một ngày. Ghi số kết nối, lượt đọc API, lỗi và độ trễ cập nhật trước và sau mỗi thay đổi. | Lượt đọc tăng ở ngày hoặc loại không đổi thì kiểm tra phạm vi Broadcast. Độ trễ tăng chủ yếu khi dồn vào một ngày thì kiểm tra tải của API ca trống. |

Ghi lại bản build mobile, bản web, mã đơn hoặc mã báo cáo, kết quả thực tế
và trạng thái đạt, chưa đạt hoặc bỏ qua cho từng ca. Với ca Lịch, ghi thêm
ngày, loại tài nguyên, vai trò từng máy, kết quả API và trạng thái hiển thị
để phân biệt lỗi dữ liệu, Realtime và giao diện. Các ca trong bảng thao tác
trên thiết bị hoặc môi trường kiểm thử tải. Hai mục tự động phía trên chạy
riêng với bộ dữ liệu thử nghiệm.

### Đọc lại hội thoại UTH AI trên điện thoại

Bắt đầu từ một cuộc trò chuyện mới, sau đó giữ nguyên cuộc trò chuyện khi
đổi chủ đề để kiểm tra ngữ cảnh. Đặt câu hỏi mới theo cách nói hằng ngày,
gồm câu nói tắt hoặc câu nối tiếp thiếu chủ ngữ. Bảng dưới đây dùng để kiểm
tra lại các luồng đã biết. Ghi nguyên câu hỏi thử và câu trả lời liên quan
sau khi bỏ thông tin cá nhân. Đối chiếu lịch, báo cáo hoặc hộp thông báo của
tài khoản thử trước khi kết luận dữ liệu sai.

| Luồng | Chuỗi câu hỏi thử | Tiêu chí |
| --- | --- | --- |
| Chuyển từ lịch cá nhân sang tìm phòng | “Ngày mai mình có lịch gì?” → “Ngày mai nhóm mình 20 người, muốn đặt phòng máy” → “Mình muốn xem ca 3” | Lượt cuối tra phòng trống ngày mai, ca 3, đủ 20 chỗ. |
| Đổi sang hộp thư rồi hỏi tiếp | “Mình có thông báo nào chưa đọc?” → “Cái mới nhất thì sao?” | Câu nối tiếp giữ bộ lọc chưa đọc. Nút mở Thông báo dẫn tới đúng hộp thư. |
| Trạng thái báo cáo | “Báo cáo của tôi xử lý tới đâu rồi?” → chọn một mục trong danh sách trợ lý đưa ra | Trả đúng tiến độ của báo cáo được chọn, đối chiếu với mục Báo cáo của tôi. |
| Công việc và bảo trì của kỹ thuật viên | “Việc nào đang xử lý?” → “Đề xuất bảo trì của tôi đã được duyệt chưa?” → “Còn phòng H507?” | Chuyển nhóm dữ liệu từ công việc sang đề xuất và giữ đúng phòng ở câu nối tiếp. |

Khi sai, ghi **vai trò, câu hỏi hiện tại, câu trước đó, trả lời thực tế, trả
lời mong đợi** và phân loại lỗi thành nhận diện ý định, giữ ngữ cảnh, dữ liệu
hoặc điều hướng. Phân biệt câu trả lời sai với trường hợp chưa đủ dữ liệu để
đối chiếu hoặc dịch vụ đang mất kết nối.

#### Ghi nhận ngày 05/12/2026 trên Xiaomi

| Câu hỏi | Trả lời quan sát được | Điểm cần kiểm tra |
| --- | --- | --- |
| Ngày mai mình có 15 người mình muốn đặt một phòng máy vào ca sáng | Hiển thị bốn lựa chọn đều ở Ca 2, gồm Phòng thư viện và ba phòng máy. | Khi người dùng nói rõ phòng máy, tách kết quả phòng máy khỏi thư viện. Lịch chung ngày 06/12 còn ba phòng máy ở Ca 1, nhưng kết quả trợ lý chỉ có Ca 2. Kiểm tra lịch cá nhân có trùng ca hay không và hiển thị lý do khi một ca bị loại. |
| Ca một hiện tại đã có lịch rồi hả | Trợ lý trả lời “Mình chưa rõ ý bạn”. | Hiểu “ca một” là Ca 1 và giữ ngày, số người của lượt tìm phòng trước. Nếu trùng đơn cá nhân, nêu rõ lý do thay vì mô tả cả ca là hết phòng. |
