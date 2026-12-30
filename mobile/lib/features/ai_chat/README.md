# UTH AI (`mobile/lib/features/ai_chat/`)

> Chỉ đọc file này khi chỉnh sửa luồng UTH AI, voice chat, lịch sử chat hoặc Edge Function `classify-uth-chat`.

## 1. Cấu trúc và phân quyền vai trò
- Tách riêng giao diện, mô hình tin nhắn, điều phối hội thoại và hợp đồng `ChatRepository` (các triển khai nằm trong `ai_chat/data/`).
- Ba vai trò (**Sinh viên**, **Giảng viên**, **Nhân viên kỹ thuật**) dùng chung `ChatScreen`. Kỹ thuật viên nhận câu hỏi gợi ý về công việc và dùng `TechnicianChatRepository` tra cứu theo quyền của tài khoản.
- Widget chính trong `ai_chat/widgets/`:
  - `chat_avatar.dart`: robot, nút mở và hiệu ứng.
  - `chat_welcome.dart`: màn chào và gợi ý theo vai trò.
  - `chat_turn.dart`: ghép bong bóng tin nhắn với thẻ kết quả.
  - `chat_incident_draft_dialog.dart`: thẻ bản nháp sự cố và form báo cáo mẫu.
- Tài khoản dùng Supabase mở trang Lịch hoặc form Báo cáo thật từ chat; bản nháp sự cố chuyển mô tả và ảnh sang form để người dùng kiểm tra rồi gửi. `BookingChatRepository` xử lý lịch và trạng thái đơn của tài khoản; phản hồi mô phỏng nằm trong `test/fixtures/mock_chat_repository.dart` và được truyền tường minh trong kiểm thử.

## 2. Hội thoại, lịch sử và đồng bộ offline
- **Vòng đời phiên:** giữ cuộc trò chuyện đang mở khi app xuống nền. Khi khởi động lại app, UTH AI mở một cuộc mới; các cuộc đã lưu nằm trong menu **Lịch sử trò chuyện**.
- **Lưu trữ & đồng bộ (`ChatHistoryStore`):** dùng bộ nhớ đệm và lưu trữ bảo mật theo tài khoản; hiển thị ngay các cuộc đã tải khi mở lịch sử và làm mới ở nền. Có thể mở lượt đã lưu khi chờ mạng. Thay đổi chờ gửi được giữ lại và tự đồng bộ lại theo khoảng chờ tăng dần khi app ở tiền cảnh.
- **Nội dung lưu & ảnh:** lịch sử lưu văn bản, thẻ kết quả và ngữ cảnh hỏi tiếp; ảnh đính kèm chỉ giữ trong phiên hiện tại. Khi thử lại lượt cũ không còn ảnh, người dùng chọn lại ảnh trước khi gửi. Khi mở bản nháp báo cáo từ lượt đã lưu, cho chọn lại ảnh hoặc xác nhận tiếp tục không ảnh.
- **Phân trang:** mở mặc định 20 cuộc gần nhất và 30 lượt gần nhất mỗi cuộc; tải trang kế tiếp theo thời điểm và ID khi chọn xem thêm.
- **Xóa tin / xóa cuộc:**
  - Khi xóa tin, Supabase bỏ nội dung của lượt đó và giữ dấu xóa để bỏ qua bản ghi đến muộn.
  - Trong **Lịch sử trò chuyện**, nhấn giữ một cuộc để chọn rồi chạm thêm các cuộc cần xóa; biểu tượng chọn tất cả và thùng rác nằm cạnh tiêu đề.
  - Chọn tất cả và xác nhận xóa sẽ xóa cả cuộc đang mở lẫn các cuộc chưa tải của tài khoản. Khi mất mạng, yêu cầu xóa được giữ để đồng bộ lại; xóa tất cả dùng thời điểm xác nhận để giữ các cuộc mới tạo sau đó.
- **Dừng trả lời:** khi trợ lý đang soạn, nút **Gửi** đổi sang **Dừng trả lời** để hủy lượt chờ và yêu cầu mạng trên thiết bị, bỏ qua kết quả đến muộn và giữ câu đang soạn trong ô nhập.

## 3. Quyền riêng tư và giới hạn lượt gọi
- `ChatController` giữ câu hỏi gốc trong bong bóng của người gửi. Yêu cầu dữ liệu người khác được từ chối tại chỗ. `ChatHistoryPrivacy` che dữ liệu nhạy cảm khi lưu và đọc lịch sử, giữ nguyên câu hỏi quyền hạn không chứa dữ liệu cá nhân. Supabase lọc lại bản ghi từ app.
- Edge Function chặn các mẫu thông tin nhạy cảm thường gặp trước khi gọi Gemini và dùng `consume_uth_ai_request` để giới hạn **5 lượt gọi/phút theo tài khoản** trên tất cả tiến trình.

## 4. Nhập giọng nói
- Ô nhập của kỹ thuật viên hỗ trợ cả văn bản và giọng nói.
- `ChatVoiceSheet` mở từ nút micro, báo khi bắt đầu nghe và hiển thị lời nhận diện trong lúc giữ nút. Quyền micro được hỏi khi bắt đầu nói; khi đóng bảng, app hủy phiên đang nghe.
- `ChatVoiceInput` ưu tiên tiếng Việt chế độ đọc chính tả. Phần nháp hiện có làm tiền tố cho lời nói. Khi thả nút, app chờ kết quả cuối để gửi; nếu chỉ có kết quả tạm hoặc thiết bị tự ngừng nghe khi đang giữ nút, đưa văn bản vào ô nhập để kiểm tra.
- Hậu xử lý giọng nói cuối: sửa “ca chưa” / “buổi chưa” thành “ca trưa” / “buổi trưa” khi câu đang chọn ca; giữ nguyên câu hỏi trạng thái (vd. “đã đặt ca chưa?”) và văn bản nhập bằng bàn phím.

## 5. Xử lý tiếng Việt và các Repository nội bộ
- Bộ đọc tiếng Việt dùng chung hỗ trợ câu có dấu, không dấu, ngày viết bằng chữ và cách nói số người thường gặp; lượt hỏi tiếp chỉ thay chi tiết người dùng nêu. Lịch trống, đơn cá nhân, báo cáo và công việc luôn lấy từ nguồn dữ liệu trong app.
- **Tìm phòng & thiết bị (`AvailabilityChatRepository`):**
  - `AvailabilityQuestion` đọc số người, lời đính chính, ca rời, khoảng ca và ca loại trừ. `shiftIndices` lưu các ca kết hợp theo chỉ số từ 0 đến 3. Lịch sử cũ không có trường này vẫn dùng `shift`.
  - Khi hỏi “phòng thứ hai”, tính thứ tự theo mã phòng khác nhau trong kết quả ngay trước đó. Khi so sánh sức chứa, chỉ xét các phòng vừa gợi ý. Tra lại lịch qua `BookingController` trước khi trả thẻ mới. Chọn phòng trong chat vẫn cần xác nhận trong luồng đặt phòng.
  - Tra qua `BookingController` cho sinh viên và giảng viên. Lượt hỏi tiếp giữ ngày, ca, số người hoặc thiết bị đang tìm (yêu cầu phòng máy thì giữ phạm vi phòng máy). Nhận số ca viết bằng số hoặc chữ.
  - Chỉ tải đăng ký của chính người dùng trong ngày cần tra để kiểm tra trùng ca; kết quả báo rõ ca trùng với đơn cá nhân đang giữ chỗ.
  - Gemini chỉ nhận câu hiện tại và cờ ngữ cảnh; dữ liệu lịch bận và điều kiện lượt trước giữ trong app. Thẻ kết quả mở đúng tab, ngày và ca trong Lịch để người dùng tự xác nhận đăng ký.
- **Lịch cá nhân & trạng thái đăng ký:**
  - Dùng chung bộ đọc ngày với tra phòng. Lịch theo thứ hoặc ngày/tháng/năm truy vấn theo giờ Việt Nam và lọc theo tài khoản tại Supabase.
  - Khi hỏi trạng thái đơn, đối chiếu tên hoặc mã phòng/thiết bị (kể cả không dấu). Nếu chỉ nêu tài nguyên, ưu tiên đơn có ca hôm nay (kể cả bị từ chối); nếu vẫn nhiều đơn khớp, cho chọn ngày và ca ngay trong hội thoại. Câu hỏi chung không nêu tài nguyên thì xem đơn gần nhất.
  - Câu hỏi nối tiếp về địa điểm hoặc ca dùng kết quả lịch ngay trước đó, nhớ ngày đã tra (kể cả khi chưa có đơn) và giới hạn theo ca được hỏi. Khi chuyển sang tìm phòng trống, câu hỏi thêm về ca giữ ngày và số người của lượt tìm phòng; câu chọn ca tiếp theo dùng lượt này.
- **Thông báo & đề xuất (`LabActivityChatRepository`):** tra hộp thông báo qua `NoticeStore` (3 vai trò) và trạng thái đề xuất qua `MaintenanceProposalController` (kỹ thuật viên). Hỏi tiếp giữ chủ đề để lọc thông báo đã đọc/chưa đọc hoặc lọc đề xuất theo tài sản/trạng thái; từ kết quả mở thẳng màn tương ứng.
- **Hướng dẫn & báo cáo (`LabHelpChatRepository`):** giới thiệu UTH Lab theo vai trò, giữ chủ đề ứng dụng khi hỏi tiếp “tất cả”, trả lời quy định và tra báo cáo đã gửi của tài khoản. App xử lý trực tiếp phần giới thiệu rõ ràng; Gemini có thể nhận diện các chủ đề hướng dẫn/tra cứu khác. Khi tra báo cáo theo số thứ tự, đối chiếu đúng danh sách đã hiển thị rồi lấy trạng thái mới nhất theo mã báo cáo và tài khoản.
- **Công việc kỹ thuật (`TechnicianChatRepository`):** kết hợp trạng thái, mức gấp hoặc không gấp và mã phòng trong tiêu đề hoặc vị trí. Chỉ lọc công việc tài khoản được phép xem.

## 6. Câu hỏi công khai về trường UTH (`GeminiChatRepository` & `UthCampusChatRepository`)
- Câu hỏi công khai về trường UTH tiếp tục dùng luồng tra cứu tài liệu, kể cả câu về ngành học có nhắc phòng máy hoặc thiết bị. Decision 2 đánh giá phạm vi và nguồn khi cần. Luồng soạn câu trả lời công khai ưu tiên 3.5 Flash-Lite, dự phòng 3.1.
- Khi hỏi nối tiếp về trường, app gửi câu hiện tại kèm mã chủ đề công khai lượt trước (vd. `university`, `universityMajors`). Với “ở đó”, chỉ bổ sung tên cơ sở công khai nếu lượt trước đã xác định được cơ sở. Câu hỏi mơ hồ về ứng dụng được hỏi lại tại chỗ.
- **Tổng hợp & nút Xem nguồn:** Edge Function tra dữ kiện trong `supabase/functions/classify-uth-chat/uth-knowledge.ts` để Gemini soạn câu trả lời; app hiện nguồn qua nút **Xem nguồn**. Khi thêm chủ đề công khai, cập nhật tài liệu trong kho và triển khai lại Edge Function.
- **Đồng bộ ngành học (Supabase Cron):** đọc danh mục Phòng Đào tạo UTH hằng ngày lúc **05:00** giờ Việt Nam và kiểm tra, lưu lúc **05:02**. Tác vụ khóa 2026 giữ bản đọc thành công gần nhất nếu nguồn lỗi hoặc đổi cấu trúc; Edge Function dùng bản dự phòng `uth-programs-2026.ts` khi chưa đọc được dữ liệu đồng bộ. Tổng ngành tính mỗi ngành một lần dù có nhiều chương trình.
- **Cơ sở & thông tin chung (`UthCampusChatRepository`):**
  - Dùng chung câu trả lời cho số lượng và danh sách cơ sở; hỏi một cơ sở cụ thể thì hiện riêng địa chỉ cơ sở đó.
  - Trả lời về Hiệu trưởng (theo tin UTH ngày 19/11/2026) và các hướng đào tạo CNTT (theo công bố tuyển sinh chính quy 2026). Khi chưa xác minh được môn học hoặc khóa được hỏi, câu dự phòng dẫn về danh mục Phòng Đào tạo.
- **Nguồn đối chiếu công khai:**
  - Danh mục Phòng Đào tạo UTH: https://daotao.ut.edu.vn/danh-sach-nganh-chuyen-nganh-dao-tao/
  - Thông tin tuyển sinh UTH 2024 (đối chiếu 29/11/2026): https://tuyensinh.ut.edu.vn/wp-content/uploads/2024/07/THONG-TIN-TUYEN-SINH_UTH.pdf
  - Trang liên hệ UTH (đối chiếu 29/11/2026): https://erp.ut.edu.vn/contactus
  - Tin UTH ngày 19/11/2026: https://tuyensinh.ut.edu.vn/uth-dat-ten-giang-duong-vinh-danh-pgs-ts-dong-van-huong/
  - Công bố tuyển sinh chính quy 2026: https://tuyensinh.ut.edu.vn/thong-bao-diem-chuan-trung-tuyen-dai-hoc-chinh-quy-tai-uth-nam-2026/

## 7. Gemini Function Calling cho tra cứu nghiệp vụ

- AppRouter truyền vai trò phiên vào `GeminiChatRepository`. Ngoài luồng trường, `ChatPlan` nhận diện cấu trúc phức tạp trước khi tra cứu. Câu đơn ưu tiên nội bộ. `tools_v1` với `planVersion: 2` gửi câu hiện tại, loại ngữ cảnh và cờ khả dụng. Tìm kiếm gần đây trong bốn lượt được giữ tại máy. Không gửi ảnh, lịch sử nguyên văn hay bản ghi nghiệp vụ. Nếu kế hoạch không hợp lệ, hỏi lại để tránh trả lời thiếu điều kiện.
- Edge xác thực tài khoản, kiểm tra thông tin nhạy cảm và quota trước khi chọn công cụ theo vai trò trong profiles. Mỗi yêu cầu công cụ dùng 3.1 Flash-Lite, chuyển sang 3.5 Flash-Lite tối đa một lần khi gặp lỗi tạm thời. Không gọi Decision 2 cho nhánh này. Log tổng token nếu API trả usageMetadata. Free Tier phụ thuộc dự án Google, không có cơ chế tự khóa chi phí trên tài khoản đã bật billing.
- Sinh viên và giảng viên có thể tra phòng, thiết bị, lịch cá nhân, trạng thái đơn gần nhất và báo cáo. Kỹ thuật viên có thể lọc công việc. Cả ba có thể nhận yêu cầu làm rõ. Edge và Flutter kiểm tra lại tên, trường, kiểu và giới hạn giá trị. Bản cũ nhận một lệnh đọc. Từ v34, kế hoạch có thể ghép lịch cá nhân và tìm phòng hoặc thiết bị cùng ngày. Kiểm tra toàn bộ trước khi chạy, lọc ca bận nếu yêu cầu rảnh. Từ v35, Edge thu hẹp danh sách công cụ và trường được phép khi sửa tìm kiếm, chặn tự thêm lịch, ngày và phép cộng khi chỉ thay tổng. Lệnh hỗ trợ thay tổng, cộng trừ, loại ca và lọc việc chưa xong theo ngày tạo. Bản mới dùng gợi ý cục bộ ngay khi có kết quả ghép, không gọi thêm model. Edge giữ `summary_v1` cho bản cũ. Flutter lấy kết quả qua repository của phiên, dựng câu trả lời và thẻ tại chỗ. Mọi thao tác ghi vẫn qua giao diện xác nhận hiện có.
- Với `planVersion: 2`, phạm vi tùy chọn `scope: size` chỉ cho một thao tác đặt tổng, thay đổi tương đối hoặc khôi phục sĩ số. Tổng rõ ràng có thể xử lý trực tiếp qua bộ kiểm tra lệnh Flutter. `restorePeople` chỉ dùng khi `canRestore` bật. Sĩ số cũ gần nhất khác giá trị hiện tại được lấy cục bộ trong bốn lượt cùng ngày, mã lớp và loại phòng. Không gửi giá trị cũ cho model. Phạm vi `availability` loại lệnh lịch cá nhân và không tự dùng lại tìm kiếm cũ. Câu mơ hồ hỏi lại về mã phòng hay nhu cầu tìm chỗ trống.
- Từ v33, ngày tương đối rõ ràng được kiểm tra theo giờ Việt Nam. Khi hỏi tiếp về sĩ số, “tăng lên” thay tổng số, “tăng thêm” cộng vào số cũ. Công việc đang làm dở dùng bộ lọc đang xử lý. Câu hỏi về các hướng học AI ưu tiên danh mục theo khóa. Câu hỏi về đường của cơ sở 3 dùng nguồn địa chỉ và có thể trả lời từ dữ liệu cục bộ khi dịch vụ lỗi.
- Triển khai `classify-uth-chat` kèm `chat-tools.ts` trước khi phát hành mobile mới. Giữ `GEMINI_API_KEY` ở Edge. Ứng dụng cũ không gửi mode nên tiếp tục dùng giao thức cũ. Kiểm tra bằng `deno check index.ts` và `node --experimental-strip-types --test classify-uth-chat.test.mjs` trong thư mục hàm, sau đó chạy hai bộ test Gemini và tra phòng trong mobile.
