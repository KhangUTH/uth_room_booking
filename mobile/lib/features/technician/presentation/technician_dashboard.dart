import 'package:flutter/material.dart';
import 'package:uth_room_booking/features/notifications/models/app_notice.dart';
import 'package:uth_room_booking/features/technician/controllers/technician_work_controller.dart';
import 'package:uth_room_booking/features/technician/models/task_filter.dart';
import 'package:uth_room_booking/features/technician/models/technician_task.dart';
import 'package:uth_room_booking/features/technician/widgets/technician_attention_card.dart';
import 'package:uth_room_booking/features/technician/widgets/technician_panel.dart';
import 'package:uth_room_booking/shared/widgets/empty_state_card.dart';
import 'package:uth_room_booking/theme/app_colors.dart';
import 'package:uth_room_booking/theme/app_text_sizes.dart';

const _pale = Color(0xFFE1F0F0);
const _line = Color(0xFFDCE8E9);
const _muted = Color(0xFF526E74);

class TechnicianDashboard extends StatelessWidget {
  const TechnicianDashboard({
    super.key,
    required this.work,
    required this.onWork,
    required this.onNotifications,
    required this.onAssets,
    required this.onMaintenance,
    this.notices,
  });

  final TechnicianWorkState work;
  final ValueChanged<TaskFilter?> onWork;
  final VoidCallback onNotifications;
  final VoidCallback onAssets;
  final VoidCallback onMaintenance;
  final List<AppNotice>? notices;

  int _count(TaskFilter filter) => work.jobs.where(filter.matches).length;

  @override
  Widget build(BuildContext context) {
    // The inbox keeps the original text even after a report is cancelled.
    final latestNotice = notices
        ?.where((notice) => notice.title != 'Có báo cáo sự cố mới')
        .firstOrNull;
    final attention = work.jobs
        .where((job) => job.status != TaskStatus.completed)
        .take(2);
    return SingleChildScrollView(
      child: Stack(
        children: [
          const Positioned(
            left: 0,
            right: 0,
            top: 0,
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
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TechnicianPanel(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 14,
                      horizontal: 6,
                    ),
                    child: IntrinsicHeight(
                      child: Row(
                        children: [
                          for (final status in const [
                            TaskFilter.pending,
                            TaskFilter.active,
                            TaskFilter.completed,
                          ]) ...[
                            if (status != TaskFilter.pending)
                              const VerticalDivider(width: 1, color: _line),
                            Expanded(
                              child: Column(
                                children: [
                                  Text(
                                    '${_count(status)}',
                                    style: const TextStyle(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.bold,
                                      fontSize: AppTextSizes.metric,
                                    ),
                                  ),
                                  Text(
                                    status == TaskFilter.completed
                                        ? 'Hoàn thành'
                                        : status.label,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: _muted,
                                      fontSize: AppTextSizes.caption,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                const Text(
                  'Hôm nay bạn cần làm gì?',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: AppTextSizes.section,
                  ),
                ),
                const SizedBox(height: 10),
                _actionRow(
                  _Shortcut(
                    Icons.warning_amber_outlined,
                    'Tiếp nhận sự cố',
                    '${_count(TaskFilter.pending)} sự cố đang chờ',
                    () => onWork(TaskFilter.pending),
                    featured: true,
                  ),
                  _Shortcut(
                    Icons.build_outlined,
                    'Công việc của tôi',
                    '${_count(TaskFilter.active)} việc đang xử lý',
                    () => onWork(TaskFilter.active),
                  ),
                ),
                const SizedBox(height: 12),
                _actionRow(
                  _Shortcut(
                    Icons.apartment_outlined,
                    'Phòng, thiết bị',
                    'Tài sản phụ trách',
                    onAssets,
                  ),
                  _Shortcut(
                    Icons.post_add,
                    'Đề xuất bảo trì',
                    'Tạo và xem đề xuất',
                    onMaintenance,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Việc cần chú ý',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: AppTextSizes.section,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => onWork(null),
                      child: const Text('Xem tất cả'),
                    ),
                  ],
                ),
                if (attention.isEmpty && work.loading)
                  const LinearProgressIndicator()
                else if (attention.isEmpty && work.loadFailure != null)
                  TextButton(
                    onPressed: () => onWork(null),
                    child: const Text('Chưa tải được công việc. Thử lại'),
                  )
                else if (attention.isEmpty)
                  const EmptyStateCard(
                    title: 'Chưa có việc cần chú ý',
                    message: 'Công việc cần tiếp nhận hoặc đang xử lý sẽ xuất hiện tại đây.',
                  ),
                for (final job in attention)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TechnicianAttentionCard(
                      job: job,
                      onTap: () => onWork(
                        job.status == TaskStatus.pending
                            ? TaskFilter.pending
                            : TaskFilter.active,
                      ),
                    ),
                  ),
                if (latestNotice != null) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Thông báo',
                    style: TextStyle(
                      fontSize: AppTextSizes.section,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TechnicianPanel(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: _pale,
                        foregroundColor: AppColors.primary,
                        child: Icon(latestNotice.icon),
                      ),
                      title: Text(
                        latestNotice.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: AppTextSizes.item,
                        ),
                      ),
                      subtitle: Text(
                        latestNotice.message,
                        style: const TextStyle(fontSize: AppTextSizes.caption),
                      ),
                      onTap: onNotifications,
                    ),
                  ),
                ] else if (notices?.isEmpty ?? true) ...[
                  const SizedBox(height: 12),
                  const EmptyStateCard(
                    title: 'Chưa có thông báo',
                    message: 'Thông báo về công việc và bảo trì sẽ xuất hiện tại đây.',
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionRow(Widget first, Widget second) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: first),
        const SizedBox(width: 12),
        Expanded(child: second),
      ],
    ),
  );
}

class _Shortcut extends StatelessWidget {
  const _Shortcut(
    this.icon,
    this.title,
    this.subtitle,
    this.onTap, {
    this.featured = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool featured;

  @override
  Widget build(BuildContext context) => TechnicianPanel(
    featured: featured,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: featured ? Colors.white24 : _pale,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Icon(
                  icon,
                  size: 21,
                  color: featured ? Colors.white : AppColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: TextStyle(
                fontSize: AppTextSizes.action,
                fontWeight: FontWeight.bold,
                color: featured ? Colors.white : null,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: AppTextSizes.caption,
                color: featured ? Colors.white : _muted,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
