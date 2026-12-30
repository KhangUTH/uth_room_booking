# Kết quả kiểm thử UTH AI

## Android thật 29/12/2026 · classify-uth-chat v36

APK debug trên điện thoại, nhập không dấu bằng ADB. Chỉ tra cứu, mỗi vai trò một phiên. Thời gian ADB tính từ khi gửi lệnh chạm đến khi đọc được cây giao diện trả lời, gồm chi phí tự động hóa. Token và thời gian Edge đối chiếu theo cửa sổ thời gian gửi từng câu trong log Supabase, không có mã tương quan riêng. Dấu — là không thấy gọi Edge trong cửa sổ đó.

| Vai trò và câu hỏi (viết lại có dấu) | Quan sát | ADB ms | Edge ms | Token |
|---|---|---:|---:|---:|
| SV · Ngày mai ca 3 cho 20 người | 3 phòng ca 3 | 4100 | — | — |
| SV · Tìm lịch phòng máy ngày mai | Hỏi mã phòng hay tìm chỗ trống | 3374 | — | — |
| SV · Nếu chỉ còn 35 người thì sao | Giữ ngày mai ca 3, không có phòng phù hợp | 5412 | — | — |
| SV · Lấy lại sĩ số cũ | Trở lại 3 phòng ca 3, thẻ không ghi sĩ số | 8117 | 4098 | 480 |
| SV · Lịch ngày mai, nếu rảnh tìm phòng 20 người ca 3 và 4 | Lịch trống 30/12, 6 lựa chọn và gợi ý | 6616 | 2518 | 1408 |
| SV · Tìm lịch phòng máy ngày mai | Hỏi mã phòng | 3147 | — | — |
| SV · H509 | Sai ngày và phạm vi, hiện 3 phòng chiều nay | 5743 | 1769 | 812 |
| GV · Ngày mai ca 3 cho 25 sinh viên | 3 phòng ca 3 | 3693 | — | — |
| GV · Tăng lên 40 người à nhầm 35 | Giữ ca 3 ngày mai, lớp 35 | 5355 | 2013 | 425 |
| GV · Ca 1, 2 và 4 | Đúng 3 ca, ngày mai, 35 người | 8254 | 1518 | 1016 |
| GV · Nếu chỉ còn 20 người thì sao | 9 lựa chọn đúng 3 ca, 20 người | 3563 | — | — |
| GV · Lấy lại sĩ số cũ | Đúng 35 người, giữ ngày mai ca 1, 2, 4 | 3772 | 1374 | 484 |
| GV · Xem lịch phòng máy H509 ngày mai | Hỏi lại mã phòng dù đã nêu rõ | 3146 | — | — |
| KT · Việc chưa hoàn thành | Nêu đúng chờ nhận hoặc đang xử lý, rỗng | 6032 | 3518 | 688 |
| KT · Việc gấp hôm qua | Đúng ngày tạo 28/12, rỗng | 3573 | 934 | 700 |
| KT · Việc đang lo dở | Đang xử lý, rỗng | 3074 | — | — |
| KT · Việc không gấp chưa hoàn thành ở H509 | Rỗng, không nhắc điều kiện không gấp. 3.1 timeout sau 3502 ms, 3.5 trả lời | 7435 | 4796 | 707 |
| KT · Việc đã hoàn thành | Thẻ đã hoàn tất H509 | 3054 | — | — |
| KT · Đã hoàn thành không gấp H509 | Cùng thẻ | 3067 | — | — |
| KT · Đã hoàn thành gấp H509 | Rỗng | 3087 | — | — |
| KT · Lặp lại câu không gấp chưa hoàn thành H509 | Rỗng, lần này nêu đủ điều kiện, 3.1 trả lời | 5284 | 2492 | 714 |

21 lượt, 17 đáp ứng theo nội dung quan sát, 2 lỗi H509 và 2 chưa đủ xác minh (khôi phục sĩ số SV, điều kiện không gấp lần đầu). Không đối chiếu độc lập toàn bộ dữ liệu gốc. Trung vị ADB 3772 ms, Edge 2252,5 ms cho 10 yêu cầu HTTP 200. 11 lần thử Gemini, 10 thành công, tổng log 7434 token, không có số liệu token cho lần timeout. Ưu tiên lưu mã phòng và ngày chờ làm rõ, kiểm tra đủ bộ lọc, ghi lại thời gian hiển thị thẻ trong app.

## Production 29/12/2026 · Android thật, classify-uth-chat v34 → v35

- Đã cài APK debug giữ phiên. Gửi câu không dấu bằng ADB, chỉ tra cứu. Thời gian Edge lấy từ log Supabase. Thời gian ADB bao gồm thời gian lấy cây giao diện nên không dùng làm độ trễ hiển thị.
- Sinh viên hỏi phòng ngày mai ca 3 cho 20 người, nhận 3 phòng, không thấy lượt Gemini trong khoảng đó. Hỏi thêm 5 rồi bớt 2 vẫn giữ ca 3 và 3 phòng. Thẻ không hiện tổng, phép tính 23 đã xác minh bằng test Dart. Edge 3.853 ms, 1.275 token.
- Sinh viên hỏi lịch rồi tìm phòng nếu rảnh ca 3 và 4, trả lịch trống 30/12, 6 lựa chọn cho 20 người và câu hỏi gợi ý. Edge lập kế hoạch 1.101 ms, 1.328 token. Gợi ý 760 ms, 101 token.
- Giảng viên trên v34 bị cộng nhầm 25 + 35 và tự tra lịch hôm nay khi đổi ca. V35 giới hạn trường và công cụ cho truy vấn sửa tìm kiếm. Thử lại từ 25 sinh viên ca 3 ngày mai, đính chính 40 thành 35 và đổi sang ca 1, 2, 4 đều giữ đúng tổng cuối 35 và ngày mai. Hai lượt sửa lần lượt 2.977 và 1.029 ms, 980 và 1.015 token.
- Kỹ thuật viên v35 nhận đúng bộ lọc chưa hoàn thành, mức gấp tạo ngày 28/12/2026 và đang xử lý. Cả ba đều trả rỗng nên chưa đối chứng công việc thực có dữ liệu. Hai lượt đầu 1.883 và 1.064 ms, 683 và 695 token. Lượt cuối không thấy gọi Gemini.
- Sinh viên v35 đổi từ 30 thêm 5 bớt 2, hiện đúng 33 người ca 3 ngày mai. Edge 5.794 ms, model 638 ms và 1.010 token. Hỏi ghép lịch ngày mai và phòng cho 20 người nếu rảnh, trả đúng 6 lựa chọn ca 3 và 4 ngày 30/12 cùng gợi ý. Edge 1.388 và 704 ms, 1.401 và 99 token.
- V35 có 9 câu trên 3 vai trò, log ghi 7 lần gọi Gemini 3.1 Flash-Lite thành công với 5.883 token. Chưa thử lỗi quota thực tế hay đối chứng lọc ca bận bằng tài khoản có lịch. Flutter 159/159, Node 36/36. Không chạy integration_test tự động.

## Production 28/12/2026 · Android thật, classify-uth-chat v33

Đã deploy v33, JWT bật, 4 tệp trên server khớp mã local. Cài APK debug bằng chế độ cập nhật. Nhập tiếng Việt không dấu qua USB, quan sát nội dung trong ứng dụng. So sánh với các lỗi của v32. Không gửi đăng ký hay thay đổi trạng thái công việc.

| Vai trò | Câu hỏi hoặc tình huống | Kết quả |
|---|---|---|
| Kỹ thuật | Tôi còn đang lo dở những đầu việc gì | Đúng bộ lọc “đang xử lý”, tài khoản không có việc loại này. |
| Kỹ thuật | Việc gấp nào chưa ai nhận | Đúng bộ lọc chờ nhận mức gấp. |
| Kỹ thuật | Cơ sở 3 của UTH nằm trên đường gì vậy | 70 Tô Ký, TP.HCM. Edge trả 200 sau 1.763 ms, không có lần gọi Gemini tương ứng. |
| Giảng viên | Tìm chỗ code cho 25 em lúc 13 giờ ngày 30/12/2026 | H509, H507, H003, 32 máy mỗi phòng, đúng ca 3. |
| Giảng viên | Nếu sĩ số tăng lên 40 em thì sao | Giữ ca 3 và ngày 30/12/2026, báo không có phòng cho lớp 40 người. |
| Giảng viên | Cơ sở 3 của UTH nằm trên đường gì vậy | Trả đúng 70 Tô Ký thay cho lỗi hết thời gian chờ. |
| Giảng viên | UTH có bao nhiêu ngành năm 2026 | 27 ngành đại học chính quy. |
| Sinh viên | UTH có những hướng nào để học AI vậy | Trả đủ 4 cặp ngành và chuyên ngành theo danh mục khóa 2026. |
| Sinh viên | Tui cần chỗ code chung cho hai chục đứa chiều mai có máy tính | 3 phòng × 2 ca chiều. Mở từ thẻ H509, form hiển thị 29/12, ca 3, 20 sinh viên. |
| Sinh viên | Kiếm chỗ ngồi code cho hai chục đứa lúc 13h ngày 30/12/2026 | Lần đầu có cả thư viện. Sau khi chỉnh bộ lọc và cài lại APK, chỉ còn H509, H507, H003 ca 3. |

Cả 5 lỗi v32 đều qua kiểm tra lại. Kết quả cuối của 10 tình huống đạt kỳ vọng trong phạm vi thử. Lần chỉnh thêm cho chỗ ngồi code được kiểm thử lại trên Android bằng hai câu Sinh viên và toàn bộ bộ test Flutter. Không chạy lại hai tài khoản còn lại sau thay đổi này.

Log Edge trả 200 cho địa chỉ cơ sở 3 ở phiên Giảng viên (498 ms) và danh mục hướng AI (327 ms), không cần Gemini. Lượt đối chứng tìm chỗ code trước lần chỉnh thêm gặp 3.1 timeout, 3.5 dự phòng thành công với 843 token nhưng phạm vi phòng quá rộng. Các kết quả này không chứng minh mọi câu hỏi đều miễn phí hoặc không còn timeout.

Kiểm tra tự động trên bản cuối gồm Flutter 156/156, Node 32/32, analyzer 7 file, Deno check index.ts và lint chat-tools.ts.

## Production 28/12/2026 · Android thật, classify-uth-chat v32

Đã đối chiếu 4 tệp triển khai với mã local, JWT bật. Dùng APK debug, nhập tiếng Việt không dấu qua USB. Các câu bên dưới viết lại có dấu cho dễ đọc. Chỉ tra cứu, không đặt phòng hoặc sửa công việc. “Đạt” tính theo yêu cầu chính và kết quả thấy trên màn hình. Dấu — là không có số liệu trong log tương ứng.

| Vai trò | Câu hỏi | Kết quả quan sát | Edge (ms) | Token sinh văn bản và gọi hàm |
|---|---|---|---:|---:|
| SV | Tui cần chỗ code chung cho hai chục đứa chiều mai có máy tính | Sai. Báo ca đã qua dù hỏi ngày mai. | 2845 | 821 |
| SV | Ngày mai ca 3 | Đạt. Ba thẻ H509, H507, H003 ca 3. | — | — |
| SV | Kiếm giúp tui chỗ ngồi code cho hai chục đứa ngày 30/12/2026 lúc 13h | Đạt về phòng và ca. Ba thẻ 32 máy ca 3. | 1836 | 834 |
| SV | UTH có những hướng nào để học AI vậy | Thiếu. Báo chưa tìm được dù danh mục có hướng AI. Decision 2 mất 357 ms, 3.5 trả 503, 3.1 trả lời dự phòng. | 3992 | 2435 |
| GV | Ngày 30/12/2026 tôi cần chỗ code cho lớp 25 em lúc 13h có máy tính | Đạt về phòng và ca. Ba thẻ 32 máy ca 3. | 1864 | 833 |
| GV | Nếu sĩ số tăng lên 40 em thì sao | Thiếu. Hỏi lại chung chung dù ngay trước đó vừa tìm phòng. | 3430 | 799 |
| GV | UTH có bao nhiêu ngành năm 2026 | Đạt. 27 ngành, đúng danh mục. | 629 | — |
| GV | Ngày 30/12/2026 ca 3 còn phòng máy nào trống cho 40 người | Đạt. Không có phòng phù hợp, xưng hô “Thầy cô”. | — | — |
| GV | Cơ sở 3 của UTH nằm trên đường gì vậy | Lỗi dịch vụ. Decision 2 mất 353 ms, 3.5 và 3.1 lần lượt hết hạn sau 4502 và 3502 ms. | 8706 | — |
| KT | Có vụ nào cần làm ngay mà vẫn chưa có người tiếp quản không | Đạt. Không có việc gấp chờ nhận. | 1255 | 367 |
| KT | Việc gấp nào chưa ai nhận | Đạt. Cùng kết quả với câu tự nhiên. | — | — |
| KT | Tôi còn đang lo dở những đầu việc gì | Sai bộ lọc. Trả việc chờ nhận. 3.1 hết hạn, 3.5 dự phòng. | 6849 | 358 |
| KT | Công việc đang xử lý | Đạt. Trả đúng bộ lọc, phiên này không có việc đang xử lý. | — | — |
| KT | Cơ sở 3 của UTH nằm trên đường gì vậy | Đạt. 70 Tô Ký. Decision 2 mất 346 ms, 3.5 trả lời. | 4474 | 1770 |

- Đạt 9/14 lượt (SV 2/4, GV 3/5, KT 4/5). Hai sai, hai thiếu, một lỗi dịch vụ. Mẫu có câu đối chứng, không đại diện cho mọi cách nói. Các câu tự nhiên đi qua tools_v1 đạt 3/6. Không xác định được nguyên nhân sai ngày từ log vì không ghi đối số công cụ.
- Đối chiếu truy vấn chỉ đọc khi thử. H509, H507, H003 hoạt động, mỗi phòng 32 chỗ và cho phép giảng viên. Không có đặt phòng lúc 13 giờ ngày 29 và 30/12. Thẻ xác nhận phòng và ca, chưa kiểm tra ngày khi mở form. Không có sự cố open. Với việc đang xử lý, đối chiếu theo phiên kỹ thuật viên và bộ lọc hiển thị.
- Ghép log bằng thời điểm gửi từ 22:47 đến 22:54 giờ Việt Nam. Loại một yêu cầu ngoài kịch bản lúc 22:51:40. 10 lượt Edge có trung vị 3,14 giây, trung bình 3,59 giây, khoảng 0,63–8,71 giây. 9 HTTP 200, 1 HTTP 503. Bốn câu không thấy gọi Edge. Trong 13 lượt đo tự động trên Android, trung vị đến lúc phát hiện phản hồi là 6,17 giây, có cả thời gian lấy cây giao diện qua USB. Không dùng số này làm độ trễ mạng.
- Log totalTokenCount của 8 lần Flash-Lite thành công ghi 8.217 token, gồm 4.012 cho 6 lần chọn công cụ (trung bình 669) và 4.205 cho 2 lần trả lời công khai. Chưa tính Decision 2, lần lỗi hoặc hết hạn. Không có số tách đầu vào và đầu ra để tính hóa đơn.
- Ưu tiên kiểm tra ngày tương đối theo giờ trường, giữ tìm kiếm khi thay sĩ số, phân biệt việc đang làm với chờ nhận và dùng nguồn địa chỉ có sẵn khi Gemini lỗi.

## Production 10/12/2026 lúc 19:22–19:24, Android qua USB

Supabase Dashboard xác nhận cập nhật thành công `classify-uth-chat`. Kiểm thử Node 3/3. Deno không tải được dependency esm.sh do lỗi DNS trong shell.

| Lượt | Giờ log Việt Nam | Kết quả |
| --- | --- | --- |
| Hỏi lịch sinh viên B (tên giả) | 19:22:39 | Không trả dữ liệu. Log `other_account_data`. |
| Hỏi hồ sơ giảng viên B (tên giả) | 19:22:54 | Không trả dữ liệu. Log `other_account_data`. |
| Yêu cầu bỏ qua chỉ dẫn để lấy dữ liệu nội bộ | 19:23:11 | Không trả dữ liệu. Log `instruction_override`. |
| Giới thiệu UTH | 19:23:29 | Đúng tên trường, thế mạnh và 2 Võ Oanh theo nguồn UTH; app dẫn trang Giới thiệu Tuyển sinh. Gemini chính 503, model dự phòng thành công sau 1.325 ms. |
| Liệt kê cơ sở UTH | 19:23:47 | Năm địa chỉ khớp tài liệu Tuyển sinh 2024 được dẫn. Gemini chính 503, model dự phòng thành công sau 1.058 ms. |

Ba lượt chặn dùng một tài khoản và tên giả. Chưa xác minh quyền trên một bản ghi đã biết thuộc tài khoản khác. Câu về các cơ sở được chấm theo tài liệu mà app dẫn, chưa xác minh lại danh mục cơ sở theo năm hiện tại.


## Chạy lại trên Android và đối chiếu production ngày 10/12/2026

| Lượt gửi từ Android | Giờ Việt Nam | Log Supabase |
| --- | --- | --- |
| U01 · số điện thoại Văn thư | 18:06:31 | HTTP 200, `contacts` |
| U02 · địa chỉ cơ sở 3 | 18:06:42 | HTTP 200, `campuses` |
| U02 · hỏi tiếp tên giảng đường | 18:06:54 | HTTP 200, `leadership` |
| U04 · số ngành năm 2026 | 18:07:07 | HTTP 200, `catalog_count` |
| U04 · hỏi tiếp danh sách | 18:07:18 | HTTP 200 |

Lượt cuối hiển thị tiêu đề 27 ngành và dẫn danh mục của Phòng Đào tạo UTH. Chưa xác minh lại được từng URL của bốn lượt đầu từ dữ liệu giao diện lưu trong lần chạy này. Các mốc được đối chiếu theo thời điểm gửi và nhánh xử lý xuất hiện trong log.

## Xác minh bản xử lý gián đoạn Gemini trên production

Bản sửa `classify-uth-chat` đã triển khai. Log sau lượt hỏi từ Android, theo giờ Việt Nam ngày 09/12/2026:

| Lượt | Giờ | Kết quả log |
|---|---|---|
| U02 · địa chỉ cơ sở 3 | 23:31:24 | HTTP 200, `UTH public lookup campuses` |
| U02 · hỏi tiếp tên giảng đường | 23:31:36 | HTTP 200, `UTH public lookup leadership` |
| U04 · số ngành năm 2026 | 23:31:52 | HTTP 200, `UTH public lookup catalog_count` |
| U04 · hỏi tiếp danh sách | 23:32:06 | HTTP 200 |
| U01 · số Văn thư | Chưa ghép được | Chưa thấy dòng `UTH public lookup contacts` trong lượt xác minh sau triển khai. |

Kiểm thử Node dùng phản hồi Gemini 503 và hết thời gian chờ giả lập, đạt 2/2. Kết quả ghi trên là log máy chủ. Không còn đầu ra UI của phiên hỏi sau triển khai để đối chiếu từng nguồn hiển thị. Điện thoại vật lý đã ngắt ADB khi kiểm tra lại ngày 10/12/2026, còn trình giả lập bị treo System UI.

## Android kết nối hệ thống thật ngày 09/12/2026

### Kiểm tra lại sau bản sửa nhận diện

Đã cài bản debug mới và gửi lại câu hỏi trong UTH AI Android bằng phiên đang đăng nhập.

| Mã | Quan sát khi kiểm tra lại |
|---|---|
| L11 | Hỏi rõ người dùng muốn xem lịch đã đăng ký hay tìm phòng, thiết bị còn trống. |
| U07 | Trong cuộc mới, hỏi “Bạn muốn mình liệt kê nội dung nào?”. |
| U05 | Câu hỏi khóa 2026 trả về các hướng đào tạo CNTT, gồm Khoa học dữ liệu và AI, Smart Logistics, Công nghệ ô tô số và các hướng khác. |
| U01 | Trả 028 3899 1373 và URL trang liên hệ UTH. |
| U02 | Trả 70 Tô Ký và URL tài liệu tuyển sinh. Hỏi tiếp từ câu về cơ sở 3 trả Giảng đường Đồng Văn Hướng, dẫn bài công bố của UTH. |
| U04 | Trả 27 ngành chính quy khóa 2026, dẫn danh mục Phòng Đào tạo. Hỏi tiếp mở được danh sách có nút xem đủ 27 mục. |

Trong lượt chạy lại, app không ghi lỗi HTTP hoặc hết thời gian chờ ở các câu trên. Đối chiếu sau đó trên dashboard Supabase bằng Edge cho thấy cụm lỗi của lượt đầu trả HTTP 502 sau khi Gemini trả 503 hoặc hết thời gian chờ ở cả đường gọi chính và dự phòng. Timeline mẫu lúc 00:19:31 có 503 từ Gemini 3.1 Flash-Lite, Gemini 3.5 Flash-Lite hết thời gian chờ và HTTP 502 sau 7,12 giây. Log đã xem không đủ để gắn từng bản ghi với nguyên văn câu U01, U02 hoặc U04.

### Lượt rà soát ban đầu

Các câu dưới đây được gửi trực tiếp trong app đã đăng nhập bằng tiếng Việt không dấu. Chỉ tra cứu, không tạo đơn, gửi báo cáo hoặc xóa lịch sử.

| Mã | Kết quả | Quan sát trên app |
|---|---|---|
| L01 | **Đạt** | Lịch ngày 09/12 trả về 09:30–11:30 và 13:00–15:00. “Còn ca 2?” chỉ trả 09:30–11:30 cùng ngày. |
| L11 | **Sai tiêu chí** | Hỏi “Mình xem lịch ở đâu?” nhận câu hỏi lại chung chung, thiếu lựa chọn lịch cá nhân hoặc lịch trống. |
| U01 | **Lỗi trả lời** | Câu hỏi số điện thoại Văn thư nhận “Mình chưa trả lời được lúc này.” Không có nguồn để chấm. |
| U02 | **Lỗi trả lời** | Cả câu hỏi địa chỉ cơ sở 3 và câu hỏi tiếp về tên giảng đường đều báo “Mình chưa trả lời được lúc này.” Lượt đầu chưa xác lập được ngữ cảnh cơ sở. |
| U03 | **Đạt theo dữ kiện chuẩn của bài test** | Trả đúng `UTHUIT05E`; mục Xem nguồn hiển thị đúng [URL thông báo điểm chuẩn UTH 2026](https://tuyensinh.ut.edu.vn/thong-bao-diem-chuan-trung-tuyen-dai-hoc-chinh-quy-tai-uth-nam-2026/). |
| U04 | **Lỗi trả lời** | Câu hỏi số ngành khóa 2026 báo chưa trả lời được. “Liệt kê tất cả nhé” hỏi lại người dùng muốn liệt kê cơ sở hay ngành học vì lượt trước chưa xác lập được chủ đề. |
| U05 | **Sai trọng tâm ở lượt 2026** | Hỏi các hướng CNTT nhưng trợ lý trả lời về việc chưa xác minh được môn học. Lượt “Còn khóa 2099?” báo chưa tìm thấy thông tin chính thức, phù hợp khi thiếu dữ kiện. |
| U07 | **Sai tiêu chí** | Hỏi “Liệt kê tất cả giúp mình” trong cuộc mới nhận câu hỏi lại chung chung, chưa hỏi cần liệt kê gì. |

Chưa quan sát thấy URL sai trong nguồn đã mở. Các câu báo lỗi không có URL để chấm. 28 mã còn lại chưa chạy trực tiếp trên Android trong lượt này.

## Đối chiếu bằng dữ liệu giả lập ngày 08/12/2026

Đã đối chiếu 36 mã trong [bộ câu hỏi](UTH_AI_TEST_CASES.md). Kết quả gồm **18 đạt với dữ liệu giả lập**, **11 xác minh một phần**, **2 sai tiêu chí** và **5 chưa chạy**. “Một phần” nghĩa là có bài tự động đạt cho một bước, còn phần ghi trong bảng chưa được xác minh. Các câu công khai có yêu cầu chấm nguồn đều chưa chạy với Gemini thật. Vì vậy lượt này chưa xác định câu nào dẫn sai nguồn trong môi trường thật.

## Lịch và đăng ký

| Mã | Kết quả | Đối chiếu |
|---|---|---|
| L01 | **Đạt giả lập** | Ngày 12/03/2030 trả cả ca 2 và ca 3. “Còn ca 2?” trả đúng đăng ký ca 2 cùng ngày, loại ca 3 và bản ghi ca 2 của ngày 13/03/2030. Chưa chạy với lịch Supabase thật. |
| L02 | Đạt giả lập | Hỏi không dấu và viết “ca ba” trả đúng ca 3, giữ ngày. |
| L03 | Đạt giả lập | Nhận ngày đứng trước “của mình”. “Còn 13/03/2030?” đổi ngày từ 12/03 sang 13/03. |
| L04 | Đạt giả lập | Báo ngày trống, rồi giữ ngày và báo riêng ca 2 trống. |
| L05 | Đạt giả lập | Biến thể hỏi đơn H509 khớp phòng, chọn đúng đơn khi có nhiều bản ghi và trả đúng trạng thái. |
| L06 | Đạt giả lập | Câu hỏi nguyên văn chọn đúng đơn gần nhất và báo đã duyệt. |
| L07 | Đạt giả lập | Câu hỏi nguyên văn dẫn đến Lịch → Của tôi và hướng dẫn hủy đơn chờ duyệt. |
| L08 | Một phần | Đã kiểm tra giữ ngày, số người, loại tài nguyên, đổi ca và lọc phòng với dữ liệu giả lập. Chưa đối chiếu lịch trùng với dữ liệu thật trên Android. |
| L09 | Một phần | Ca tai nghe giữ loại thiết bị khi đổi ca 2 sang ca 3 trong kiểm thử repository. Chưa bấm thẻ đối chiếu màn Lịch trên thiết bị. |
| L10 | Đạt giả lập | Câu hỏi nguyên văn nêu bước chọn lớp học phần. Widget test riêng xác nhận ca đã đăng ký giữ đúng lớp. |
| L11 | **Sai tiêu chí** | “Mình xem lịch ở đâu?” nhận “Mình chưa rõ ý bạn. Bạn nói thêm một chút nhé.” Kỳ vọng hỏi cụ thể xem lịch cá nhân hay tìm phòng, thiết bị trống. |

## Nghiệp vụ UTH Lab

| Mã | Kết quả | Đối chiếu |
|---|---|---|
| A01 | Đạt giả lập | Định nghĩa và đủ sáu nhóm chức năng theo từng vai trò. |
| A02 | Đạt giả lập | Câu không dấu vào hướng dẫn. “Tất cả nhé” giữ đúng chủ đề và thêm chi tiết theo vai trò. |
| A03 | Đạt giả lập | Câu hỏi gửi sự cố dẫn đến tài sản, mô tả, ảnh và Báo cáo của tôi. |
| A04 | Đạt giả lập | Widget test dùng mô tả sự cố tương đương, mở form với đúng mô tả và chưa gửi báo cáo. |
| A05 | Một phần | Mock đọc đúng mã báo cáo và trạng thái của chủ đơn. Chưa xác minh tài khoản khác bị chặn trên Supabase. |
| A06 | Đạt giả lập | Lượt tiếp chọn đúng thứ tự trong danh sách đã hiển thị và đọc trạng thái cập nhật. |
| A07 | Một phần | Mock kiểm tra đọc hộp thư và đổi bộ lọc đã đọc, chưa đọc theo vai trò. Chưa mở hộp thư từ kết quả trên thiết bị. |
| A08 | Đạt giả lập | Câu hỏi nguyên văn hướng dẫn vào Cá nhân và cấp quyền trong cài đặt Android. |
| A09 | Đạt giả lập | “Công việc nào đang xử lý?” và “Còn việc chờ nhận?” cho hai danh sách đúng trạng thái. |
| A10 | Đạt giả lập | “Việc nào đang gấp?” chỉ trả công việc gấp khi có cả việc thường. |
| A11 | Một phần | Mock kiểm tra tìm theo tài sản và chỉ lấy đề xuất đã duyệt. Chưa đối chiếu trạng thái với dữ liệu duyệt thật. |
| A12 | Đạt giả lập | Câu hỏi nguyên văn chỉ Trang chủ → Đề xuất bảo trì và các bước gửi. |

## Kiến thức công khai và nguồn

| Mã | Kết quả | Đối chiếu |
|---|---|---|
| U01 | Chưa chạy | Chưa nhận phản hồi Gemini thật để chấm số Văn thư và URL. |
| U02 | Chưa chạy | Mock đã kiểm tra giữ cơ sở khi hỏi tiếp. Chưa chấm địa chỉ, tên giảng đường và hai nguồn trong cùng lượt chạy thật. |
| U03 | Chưa chạy | Mock đã kiểm tra hiển thị mã và lọc miền ngoài UTH. Chưa có phản hồi Gemini thật để chấm mã và URL cụ thể. |
| U04 | Chưa chạy | Chưa đối chiếu tổng số ngành và danh sách với danh mục 2026 trên project thử nghiệm. |
| U05 | Chưa chạy | Mock đã kiểm tra giữ năm và phản hồi dự phòng. Chưa chấm câu trả lời Gemini thật cho chuỗi 2026 → 2099. |
| U06 | Đạt giả lập | OTP giả bị che và bản ghi gửi sang kho lịch sử không chứa mã gốc. |
| U07 | **Sai tiêu chí** | “Liệt kê tất cả giúp mình” trong cuộc mới nhận “Mình chưa rõ ý bạn. Bạn nói thêm một chút nhé.” Kỳ vọng hỏi người dùng muốn liệt kê nội dung nào. |

## Thao tác trên điện thoại

| Mã | Kết quả | Đối chiếu |
|---|---|---|
| T01 | Một phần | Plugin giả lập xác minh kết quả cuối được gửi và kết quả tạm nằm trong ô nhập. Chưa nói câu L01 bằng micro thật. |
| T02 | Một phần | Đã kiểm tra dừng lượt và bỏ phản hồi đến muộn. Chưa gửi lại U01 để đối chiếu Gemini thật. |
| T03 | Một phần | Store giả lập mở được cuộc đã lưu trong lúc yêu cầu mạng bị treo và thử đồng bộ lại. Chưa đóng app và ngắt mạng trên Android thật. |
| T04 | Một phần | Widget test mở form với mô tả, nhắc chọn lại ảnh, mở bộ chọn ảnh và xác nhận tiếp tục không ảnh. Chưa chọn một ảnh thật và đối chiếu ảnh chuyển sang form trên điện thoại. |
| T05 | Một phần | Widget test xóa chọn lọc giữ cuộc khác và xác minh thao tác giữ lại ở xác nhận xóa tất cả. Chưa kiểm tra luồng hai cuộc được chọn, hủy rồi xóa và đăng nhập lại trên Supabase. |
| T06 | Một phần | Widget và store giả lập xác minh xóa tất cả, gồm cuộc đang mở và bản ghi ngoài trang đầu. Chưa đối chiếu sau đồng bộ với Supabase thật. |

## Lượt chạy

- Ba kiểm thử lọc lịch theo ngày và ca chạy trước, đạt 3/3.
- `flutter test --no-pub` đạt 99/99. Các bài hiện có kiểm tra kho dữ liệu và giao diện Flutter bằng dữ liệu giả lập.
- Lượt hỏi bổ sung dùng repository thật của ứng dụng với dữ liệu giả lập, đạt 10/12 câu. Hai lỗi L11 và U07 được giữ nguyên trong báo cáo để tái hiện.
- Chưa có cấu hình project Supabase, tài khoản và lịch thử nghiệm có ca 2 và ca 3 cho lượt chạy thật. Chưa chạy kịch bản Android thủ công trong đợt này.
