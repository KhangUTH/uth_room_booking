# Backend Supabase

## Khôi phục mật khẩu

Trong **Authentication → Email Templates → Reset Password**, dùng
`{{ .Token }}` trong nội dung email để người dùng nhập mã vào app. Email được
gửi tới địa chỉ đã gắn với tài khoản Supabase Auth. Cấu hình SMTP riêng trước
khi gửi tới người dùng ngoài nhóm quản lý project.

Để kiểm thử, dùng một tài khoản thử có hộp thư thật. Sau khi nhận mã và đặt
mật khẩu mới, đăng nhập lại trên app bằng mật khẩu mới. Các tài khoản demo
dùng địa chỉ giả chỉ phục vụ trình diễn đăng nhập.

Flutter dùng Supabase cho xác thực, đọc hồ sơ, lưu ảnh đại diện và đọc danh
mục tài sản trong màn Lịch, Báo cáo và luồng bảo trì của kỹ thuật viên.
Project từ xa `UTHBookingApp` có các bảng `profiles`, `rooms`, `equipment`,
`bookings` và `incident_reports`, cùng trigger tạo hồ sơ khi có tài khoản Auth.
Danh mục app lấy phòng chưa lưu trữ (`is_archived = false`) từ `rooms`
và thiết bị chung từ `equipment`
với `room_id IS NULL`. Năm thiết bị chung đã được thêm trên UTHBookingApp.
Sinh viên và giảng viên đọc ca đã giữ, tạo đơn, xem và hủy đơn chờ duyệt
qua Supabase. Ô ca chỉ nhận UUID tài sản và giờ bắt đầu. Đơn chờ duyệt
và đã duyệt giữ ca theo ràng buộc chống trùng của PostgreSQL.

Migration `connect_mobile_incident_reports_and_evidence` nối phần gửi, xem
và hủy báo cáo của sinh viên và giảng viên với `incident_reports`. Tùy
chọn hỗ trợ ngay thuộc giảng viên. Lớp học phần là tùy chọn và được lấy
từ danh sách phân công trong `teaching_sections`. Ảnh PNG
được lưu ở bucket riêng tư `incident-images` theo tài khoản, tối đa 5 MB.
Ứng dụng gửi ảnh mới dưới dạng JPEG. RPC `incident_evidence_path` trả về
đường dẫn JPEG hoặc PNG tương ứng với ảnh đã lưu của báo cáo.
App dùng RPC `technician_incident_jobs` và `advance_technician_incident`
cho luồng chuyển trực tiếp báo cáo mới đến kỹ thuật viên. Người gửi nhận
thông báo trong app khi kỹ thuật viên nhận việc và khi công việc hoàn tất.
Đề xuất bảo trì vẫn mô phỏng.

Số điện thoại được lưu trong `profiles.phone`. Tài khoản đang hoạt động
có thể sửa số của mình.

UTHBookingApp dọn tối đa 50 ảnh minh chứng mỗi lượt vào 03:15 giờ Việt Nam.
Ảnh phải quá 24 giờ và chưa gắn báo cáo mới đủ điều kiện xóa.
Để bật trên project khác, triển khai Edge Function `clean-expired-incident-photos` với
xác thực JWT, sau đó đặt URL worker và JWT anon dạng cũ của cùng project
vào Vault bằng hai tên ghi trong
[`enable_incident_photo_cleanup.sql`](operations/enable_incident_photo_cleanup.sql)
và chạy script. Script tạo thêm token riêng để worker xác thực yêu cầu.

Migration `expose_approved_technician_usage_schedule` cấp cho kỹ thuật viên
đang hoạt động quyền xem tài sản, địa điểm, ca và trạng thái của các lượt
đã duyệt hoặc hoàn thành trong tuần. API lịch kỹ thuật không trả danh tính
người đăng ký hay các trường của đơn cá nhân.

Migration `prevent_overlapping_student_room_bookings` chặn một sinh viên
giữ hai phòng có thời gian trùng nhau. Đơn chờ duyệt và đã duyệt giữ ca.
Migration `limit_lecturer_library_room_bookings` loại phòng thư viện khỏi
danh sách đặt phòng của giảng viên theo cờ `rooms.allows_teacher_booking`.
Giảng viên chọn lớp học phần khi đặt phòng máy. Đơn thiết bị chỉ cần chọn ca.

## Đặt phòng theo nhóm sinh viên

Áp dụng lần lượt hai migration `20261221095049_add_collecting_members_status.sql`
và `20261221095107_student_group_bookings.sql`. PostgreSQL cần commit migration
thêm giá trị enum trước khi sử dụng giá trị đó trong migration kế tiếp.

- `booking_settings.minimum_students` mặc định 10, đổi thành 4 trên môi trường
  demo. Trần đặt phòng nhóm lấy từ `rooms.capacity` khi tạo và duyệt đơn; `ready_pcs` tiếp tục lưu số máy sẵn sàng phục vụ kỹ thuật.
- `booking_settings.equipment_policy` chọn `pending_or_approved` (mặc định)
  hoặc `approved_only`. Admin có phiên web hợp lệ được đọc/sửa cấu hình.
- Giữ `pending` trong database để tương thích luồng duyệt hiện hành. Mobile
  ánh xạ `collecting_members` thành Đang gom nhóm và `pending` thành Chờ duyệt
  (`pending_approval` trong đặc tả). Đơn nhóm nhận `cancelled` khi hết hạn.
- Giữ chỗ tối đa 15 phút, đến sớm nhất giữa thời hạn và giờ bắt đầu ca.
  RPC tra ca trống bỏ qua giữ chỗ đã hết hạn, lần đặt tiếp theo dọn giữ chỗ
  hết hạn ngay, còn pg_cron cập nhật trạng thái mỗi phút.

RPC dùng JWT của sinh viên, mỗi giao dịch tự kiểm tra vai trò, thời hạn và
quyền đại diện/thành viên. RPC trả hàng `bookings` trừ RPC danh sách thành viên.

| RPC | Tham số | Kết quả |
| --- | --- | --- |
| `create_student_group_booking` | `p_room_id`, `p_start_time`, `p_end_time`, `p_student_count` | Giữ phòng, tạo `invite_code`, `expires_at`, `joined_count = 1` |
| `join_student_group_booking` | `p_invite_code` | Thêm sinh viên, tự chuyển `pending` khi đủ quân số |
| `cancel_student_group_booking` | `p_booking_id` | Đại diện hủy giữ chỗ hoặc đơn chờ duyệt |
| `student_group_members` | `p_booking_id` | `student_id`, `display_name`, `is_leader`, `joined_at` |
| `create_linked_equipment_booking` | `p_room_booking_id`, `p_equipment_id` | Đại diện mượn thiết bị cùng ngày/ca của phiếu cha |
| `cancel_linked_equipment_booking` | `p_booking_id` | Đại diện hủy thiết bị chờ duyệt hoặc đã duyệt trước giờ bắt đầu |

Đọc `bookings` theo RLS cho Của tôi, bỏ điều kiện `user_id = auth.uid()` ở
client khi cần cả phiếu tham gia nhóm. `user_id` là đại diện; thành viên nằm
trong `booking_members`. Thiết bị kèm theo dùng `linked_room_booking_id`.
Đại diện đọc tất cả trạng thái thiết bị của mình, thành viên đọc thiết bị
`pending` và `approved`. Mã mời dùng `uthlab://join?code=<invite_code>`.
Sau khi admin gọi RPC duyệt hiện có, cả nhóm nhận `checkin_token` và
`checkin_short_code`; Flutter vẽ QR từ `uthlab://checkin?t=<checkin_token>`.

Tiếp tục dùng kênh Realtime riêng `uth-mobile-booking-owner:<UUID tài khoản>`
và `uth-mobile-booking-slots:rooms:<YYYY-MM-DD>` / `equipment:<YYYY-MM-DD>`.
Khi thành viên gia nhập hoặc phiếu phòng/thiết bị kèm thay đổi, các tài khoản
trong nhóm nhận sự kiện `changed`. Client tải lại danh sách và thay cache.
Hủy thiết bị cập nhật `updated_at` của phiếu cha và tạo thông báo cho thành viên.

Tạo đơn phòng sinh viên mới bắt buộc dùng RPC nhóm. Dữ liệu lịch cũ vẫn đọc,
hủy, duyệt theo API hiện hành. Hai migration đã áp dụng trên UTHBookingApp ngày 21/12/2026. Phiên bản mobile mới cần được cài trên thiết bị trước khi tạo đơn phòng sinh viên.

Kiểm thử trên PostgreSQL 17 trống bằng `psql -v ON_ERROR_STOP=1` lần lượt với
`tests/database/fixtures/student_group_standalone.sql`,
`tests/database/student_group_bookings.sql` và
`tests/database/student_group_concurrency.sql`. Fixture lấy các migration
đặt lịch liên quan và mô phỏng giao diện Auth, Realtime, cron; bộ concurrency
dùng `dblink` và cần quyền kết nối socket cục bộ tới database thử nghiệm.
Trên Supabase local thật, chạy `student_group_bookings.sql` sau khi áp dụng
toàn bộ migration để kiểm tra lại quyền và sự kiện.

Migration `prepare_mobile_bookings_and_teaching_sections` và
`expose_busy_booking_slots_without_user_details` đã áp dụng trên
`UTHBookingApp`. Lớp thật được nhập vào `teaching_sections` với mã lớp,
tên lớp và UUID giảng viên được phân công.

Migration `create_booking_in_app_notifications` ghi thông báo khi tạo
đơn hoặc đổi trạng thái. Người nhận đọc và cập nhật cờ đã đọc, đã lưu
trên thông báo của mình. App làm mới hộp thông báo khi mở và mỗi 30 giây.
Migration `allow_users_to_delete_own_in_app_notifications` cho phép xóa
theo nhóm ID trong hộp thông báo của chính tài khoản.

Migration [`connect_admin_booking_review`](migrations/20261121120000_connect_admin_booking_review.sql)
cấp cho admin đang hoạt động quyền xem và duyệt hoặc từ chối đơn chờ. Web
admin và Flutter dùng chung bảng `bookings` và trigger thông báo. Áp dụng
migration này trước khi cập nhật web admin. Migration cũng nâng cấp được
project đã chạy [script duyệt lịch cũ](operations/admin/06-admin-bookings.sql).

## Backend web quản trị

- [Edge Function tạo tài khoản](functions/admin-create-user/index.ts) nằm cùng
  các Edge Function của mobile. Hàm yêu cầu JWT và phiên web quản trị còn
  hiệu lực và chỉ cấp tài khoản sinh viên, giảng viên hoặc kỹ thuật viên.
  Khi dựng môi trường khác, áp dụng migration của web admin trước,
  sau đó triển khai `admin-create-user` từ gốc repo. Khóa Service Role chỉ
  được đọc bên trong Edge Function.
- [SQL vận hành web quản trị](operations/admin/) chứa script kiểm tra, SQL
  thiết lập thủ công, bản tham chiếu và rollback. Các file này nằm ngoài
  `migrations/`; chỉ chạy script phù hợp với schema hiện có.
- [Kiểm thử CRUD quản trị](operations/admin/tests/admin-facilities-crud.sql)
  dùng `psql` và cơ sở dữ liệu thử nghiệm trống riêng, theo điều kiện ghi trong file.

## Dựng môi trường mới

1. Với Supabase CLI và Docker đang chạy, dùng `supabase start` rồi
   `supabase db reset --local` trên môi trường phát triển trống. Chuỗi trong
   `migrations/` tạo schema app trên Auth và Storage có sẵn của Supabase.
   `seed.sql` nạp danh mục phòng và thiết bị cho môi trường cục bộ.
2. Tạo tài khoản thử qua Auth với email `@ut.edu.vn` và vai trò phù hợp.
   Vai trò nằm trong metadata quản trị `app_role`. Gán lớp học phần cho tài
   khoản giảng viên nếu cần thử đặt phòng hoặc báo cáo cần hỗ trợ ngay.
3. Chạy `supabase functions serve sign-in-by-code` ở môi trường cục bộ hoặc
   triển khai hàm trong project mới bằng `supabase functions deploy sign-in-by-code`.
   Hàm đọc khóa từ biến môi trường của Supabase. Flutter chỉ dùng khóa
   publishable hoặc anon khi cấu hình URL project mới.

Repo lưu các phiên bản migration đã ghi nhận trên UTHBookingApp và bổ sung
schema nền cùng các thay đổi từng chạy qua SQL Editor. Trước khi dùng
`supabase db push` với UTHBookingApp hiện tại, đối chiếu và đồng bộ lịch sử
migration với schema đã tồn tại. Chạy lại schema nền trên project đang
có dữ liệu sẽ gây xung đột. Dữ liệu người dùng, lịch đặt, báo cáo và tệp
Storage được phục hồi qua bản sao lưu riêng khi cần.

## Bản nháp schema ban đầu

Bản nháp này có quy tắc đặt lịch cũ và cần đối chiếu với các migration
đã áp dụng trước khi tái sử dụng.

[`secure_booking_foundation.draft.sql`](secure_booking_foundation.draft.sql) dựa
trên schema hiện tại của `UTHBookingApp`. SQL này cần chạy trong một giao dịch
qua công cụ quản lý migration. Nó thay các policy và ràng buộc trên bảng hiện
có, đồng thời giữ nguyên các bản ghi và khóa chính.

- Sinh viên và giảng viên chỉ xem đăng ký, sự cố của mình. Cả hai có thể mượn
  thiết bị. Đặt nguyên phòng dành cho giảng viên. Hủy chỉ áp dụng với đơn chờ
  duyệt. Người dùng đọc hồ sơ của chính mình. Tài khoản đang hoạt động được
  sửa họ tên, số điện thoại và tùy chọn nhận thông báo qua Data API.
- Hồ sơ bổ sung `faculty`, `phone` và `notifications_enabled` theo màn hình
  Cá nhân. Khoa có thể để trống và do quản trị cập nhật. Migration
  `split_profile_codes_by_role` trên UTHBookingApp dùng `student_code` cho
  sinh viên, `lecturer_code` cho giảng viên và `employee_code` cho kỹ thuật viên.
  Khi kết nối Flutter, đổi email đăng nhập và mật khẩu qua Auth. Quyền camera
  và ảnh được quản lý trên thiết bị.
- Đơn chờ duyệt có thể trùng giờ. PostgreSQL từ chối hai đơn đã duyệt trùng
  tài sản, kể cả khi hai giao dịch duyệt đồng thời. Khoảng giờ `[bắt đầu, kết thúc)`
  cho phép hai lượt liền kề. Phòng ngừng hoạt động và thiết bị có trạng thái
  khác `available` bị chặn khi tạo và duyệt đơn.
- Kỹ thuật viên chỉ đọc phòng hoặc thiết bị thuộc phạm vi được phân công.
  Thiết bị trong phòng được phân công cũng nằm trong phạm vi này. Việc duyệt
  đơn và phân công cần backend quản trị có kiểm tra quyền. Khi duyệt hoặc từ
  chối, backend truyền ID người duyệt vào `reviewed_by`.

### Kết quả kiểm thử cục bộ

Đã chạy bản nháp thành công trên PostgreSQL 17 với bản sao cấu trúc của năm
bảng và dữ liệu giả. [Bộ kiểm thử SQL](tests/database/booking_foundation.sql)
đã kiểm tra quyền xem/sửa, quyền hủy, tài sản ngừng hoạt động, phân công kỹ
thuật và khung giờ liền kề. Một phép thử với hai kết nối độc lập xác nhận
đơn thứ hai vẫn ở trạng thái `pending` khi đơn trùng phòng đã được duyệt.

Để chạy lại trên PostgreSQL 17 trống bằng `psql`, nạp
[`standalone_auth.sql`](tests/database/fixtures/standalone_auth.sql),
[`current_schema.sql`](tests/database/fixtures/current_schema.sql) và bản nháp
theo thứ tự đó trong một giao dịch (`psql -1 -v ON_ERROR_STOP=1`). Sau đó
chạy `booking_foundation.sql` riêng. Auth trong phép thử là mô phỏng giao diện
SQL, nên cần kiểm tra lại luồng Auth/Data API và Security Advisor trên Supabase
khi triển khai. Bản sao schema là fixture kiểm thử, chưa phải migration nền
đã đăng ký của project từ xa.

## Các phần cần triển khai tiếp

- Dùng UUID của tài sản khi lưu đăng ký, báo sự cố và đề xuất bảo trì.
- Cập nhật bản nháp đăng ký cho đúng nghiệp vụ hiện tại. Sinh viên được
  đăng ký phòng cho nhóm từ 10 người trong giới hạn sức chứa. Giảng viên
  đăng ký phòng theo lớp học phần được phân công.

- Tách đơn khỏi tài sản đăng ký khi triển khai nhiều thiết bị trong một đơn.
  Mô hình chỗ ngồi cần định danh từng chỗ và kiểm tra xung đột giữa đặt chỗ
  và đặt nguyên phòng. Lịch phòng cần trả về các khung giờ đã giữ chỗ mà
  không lộ người đăng ký hoặc mục đích sử dụng.
- Thêm mã phòng, mã tài sản, cấu hình và lịch ngừng hoạt động. Tạo
  `usage_sessions` để lưu thời điểm nhận/trả và người bàn giao.
- Giữ `incident_reports` làm nguồn sự cố. Bổ sung công việc, bảo trì và log
  sửa chữa theo phạm vi phân công. Dùng bucket riêng tư `incident-images`
  với quyền theo từng sự cố và giới hạn loại, kích thước tệp.

## Cấu trúc thư mục

Migration đã áp dụng `scope_profile_reads_to_owner` giới hạn quyền đọc
`profiles` theo `auth.uid()` cho cả ba vai trò. Edge Function đăng nhập
bằng mã số tiếp tục tra cứu hồ sơ qua quyền máy chủ.

- `migrations/`: migration `<timestamp>_<ten_thay_doi>.sql` khi triển khai database.
- `tests/database/`: test quyền truy cập và ràng buộc nghiệp vụ.
- `seed.sql`: điểm vào dữ liệu giả; hiện chỉ là chú thích.

Khi thiết lập backend, dùng Supabase CLI khởi tạo cấu hình `config.toml` phù hợp môi trường. Chưa thêm cấu hình chưa được kiểm chứng vào khung này.

Thứ tự nghiệp vụ theo tài liệu: profiles → rooms/equipment → bookings và tài sản đăng ký → usage_sessions → incidents/attachments → assignments/maintenance/tasks/repair_logs → quy tắc lịch và RLS/Storage. Tạo bảng được tham chiếu trước khóa ngoại; chỉ kết nối app sau khi quyền đã được kiểm thử. Ba vai trò app: student, teacher, technician. Phần quản trị được mô tả trong tài liệu nằm ngoài app này.

Chỉ đưa cấu hình client vào app; giữ khóa quản trị ở máy chủ. Kiểm tra quyền, chống trùng lịch và chuyển trạng thái phải được thực thi ở backend.

## Bảo vệ đăng nhập UTH Lab

- **Đăng nhập bằng mã và email.** Áp dụng migration `harden_admin_auth_and_limit_code_login` trước khi triển khai lại Edge Function `sign-in-by-code`. Mobile và web admin dùng chung hàm. Edge giới hạn 12 lượt trong cửa sổ 5 phút cho mỗi cặp vai trò và mã hoặc mỗi email đã chuẩn hóa. Cùng một email dùng chung giới hạn giữa các cổng đăng nhập. PostgreSQL chỉ nhận mã băm có khóa. Yêu cầu đi thẳng tới endpoint Auth và các bản client cũ vẫn chịu giới hạn riêng của Supabase Auth.
- **MFA quản trị.** Tạm tắt mặc định. Khi triển khai lại, đặt `VITE_ADMIN_MFA_REQUIRED=true` cho web và xác minh TOTP với mỗi tài khoản quản trị đang hoạt động. Sau đó tạo migration bằng CLI từ [bản nháp MFA](enforce_admin_mfa.draft.sql) và áp dụng. Migration sẽ dừng nếu còn admin đang hoạt động chưa có TOTP đã xác minh. Sau khi bật, kiểm tra duyệt lịch, sửa tài khoản và theo dõi sự cố qua phiên có MFA.
- **CAPTCHA web admin.** Tạo widget Turnstile cho hostname web. Đặt site key ở `VITE_TURNSTILE_SITE_KEY` trong `web/.env.local` hoặc môi trường build. Đặt secret trong Supabase Edge Function Secrets với tên `ADMIN_TURNSTILE_SECRET_KEY`. Chuẩn bị hai khóa trước khi áp dụng migration `admin_login_captcha`, triển khai lại `sign-in-by-code` và phát hành bản web mới trong cùng lượt. Edge yêu cầu xác minh từ lần thử thứ 6 sau 5 lần sai. Số lần sai hết hiệu lực sau 15 phút hoặc được xóa khi đăng nhập thành công. Giới hạn 12 yêu cầu mỗi 5 phút vẫn áp dụng. Cấu hình này xác minh riêng ở Edge Function và không cần bật CAPTCHA toàn dự án trong Supabase Auth.
- **Giám sát.** Dùng Logs Explorer để theo dõi lỗi Auth và HTTP 429 của `sign-in-by-code`. PostgreSQL ghi sự kiện `uth_code_login_limit_saturation` khi ít nhất 10 mã chạm trần trong một cửa sổ, và `uth_admin_access_changed` khi quyền hoặc trạng thái admin thay đổi. Chi tiết thay đổi quyền và trạng thái nằm trong bảng riêng `private.admin_account_audit`. Lệnh từ service hoặc SQL Editor có thể không có ID người thao tác trong JWT. Để gửi cảnh báo đến người phụ trách, nối hệ thống giám sát của trường với các sự kiện này và xác định người nhận. Kiểm tra lại ngưỡng bằng dữ liệu vận hành.
