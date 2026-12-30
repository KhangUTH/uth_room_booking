import 'package:flutter/material.dart';
import 'package:uth_room_booking/features/booking/controllers/booking_controller.dart';
import 'package:uth_room_booking/features/booking/presentation/booking_history_page.dart';
import 'package:uth_room_booking/features/home/widgets/home_action_cards.dart';
import 'package:uth_room_booking/features/home/widgets/home_notice_card.dart';
import 'package:uth_room_booking/features/home/widgets/home_stats_card.dart';
import 'package:uth_room_booking/features/notifications/models/app_notice.dart';
import 'package:uth_room_booking/shared/widgets/empty_state_card.dart';
import 'package:uth_room_booking/theme/app_colors.dart';
import 'package:uth_room_booking/theme/app_text_sizes.dart';

class HomeDashboard extends StatelessWidget {
  const HomeDashboard({
    super.key,
    required this.bookings,
    this.availableRooms,
    required this.onNotifications,
    required this.onRooms,
    required this.onEquipment,
    required this.onSchedule,
    required this.notices,
    this.onRefresh,
  });

  final BookingController bookings;
  final int? availableRooms;
  final VoidCallback onNotifications;
  final VoidCallback onRooms;
  final VoidCallback onEquipment;
  final VoidCallback onSchedule;
  final List<AppNotice> notices;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final counts = bookings.homeCounts();
    final content = SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: Stack(
        children: [
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 32,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: AppColors.appBarGradient,
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(24),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HomeStatsCard(counts: counts),
                const SizedBox(height: 22),
                const _SectionTitle('Bạn muốn đăng ký gì?'),
                const SizedBox(height: 10),
                HomeActionRow(
                  first: HomeActionCard(
                    icon: Icons.desktop_windows_outlined,
                    title: 'Đặt phòng máy',
                    subtitle: availableRooms == null
                        ? 'Xem danh mục và chọn ca'
                        : 'Còn $availableRooms phòng trống',
                    onTap: onRooms,
                    featured: true,
                  ),
                  second: HomeActionCard(
                    icon: Icons.phone_android,
                    title: 'Thiết bị',
                    subtitle: 'Đăng ký sử dụng theo ca',
                    onTap: onEquipment,
                  ),
                ),
                const SizedBox(height: 12),
                HomeActionRow(
                  first: HomeActionCard(
                    icon: Icons.calendar_today_outlined,
                    title: 'Lịch của tôi',
                    subtitle: counts == null
                        ? 'Xem lịch đăng ký'
                        : '${counts.upcoming} lịch sắp tới',
                    onTap: onSchedule,
                  ),
                  second: HomeActionCard(
                    icon: Icons.schedule,
                    title: 'Lịch sử',
                    subtitle: 'Xem lượt đã dùng',
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => BookingHistoryPage(bookings: bookings),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Expanded(child: _SectionTitle('Thông báo mới')),
                    TextButton(
                      onPressed: onNotifications,
                      child: const Text(
                        'Xem tất cả',
                        style: TextStyle(color: AppColors.primary),
                      ),
                    ),
                  ],
                ),
                if (notices.isEmpty)
                  const EmptyStateCard(
                    title: 'Chưa có thông báo',
                    message: 'Thông báo về lịch đăng ký và báo cáo sẽ xuất hiện tại đây.',
                  ),
                for (final notice in notices.take(2))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: HomeNoticeCard(
                      notice.icon,
                      notice.title,
                      notice.age.isEmpty ? notice.message : notice.metadata,
                      notice.age,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    final refresh = onRefresh;
    return refresh == null
        ? content
        : RefreshIndicator(onRefresh: refresh, child: content);
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontSize: AppTextSizes.section,
      fontWeight: FontWeight.bold,
    ),
  );
}
