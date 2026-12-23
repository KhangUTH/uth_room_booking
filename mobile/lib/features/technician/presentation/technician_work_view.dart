import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/core/network/app_connection_cubit.dart';
import 'package:uth_room_booking/core/network/connection_failure.dart';
import 'package:uth_room_booking/features/technician/models/task_filter.dart';
import 'package:uth_room_booking/features/technician/models/technician_task.dart';
import 'package:uth_room_booking/features/technician/widgets/technician_page_title.dart';
import 'package:uth_room_booking/features/technician/widgets/technician_task_card.dart';
import 'package:uth_room_booking/shared/widgets/connection_status_notice.dart';
import 'package:uth_room_booking/shared/widgets/empty_state_card.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

class TechnicianWorkView extends StatelessWidget {
  const TechnicianWorkView({
    super.key,
    required this.jobs,
    required this.filter,
    required this.onFilter,
    required this.onChanged,
    this.loading = false,
    this.refreshing = false,
    this.active = true,
    this.loadFailure,
    this.onRefresh,
  });

  final List<TechnicianTask> jobs;
  final TaskFilter? filter;
  final ValueChanged<TaskFilter?> onFilter;
  final VoidCallback onChanged;
  final bool loading;
  final bool refreshing;
  final bool active;
  final Object? loadFailure;
  final RefreshCallback? onRefresh;

  Iterable<TechnicianTask> get urgentJobs =>
      jobs.where(TaskFilter.urgent.matches);

  @override
  Widget build(BuildContext context) {
    final online = context.select<AppConnectionCubit?, bool>(
      (connection) => connection?.state == true,
    );
    final now = DateTime.now();
    final matchingJobs = jobs.where((task) => filter?.matches(task) ?? true);
    final datedJobs = filter == null
        ? (matchingJobs.where((task) => task.createdAt != null).toList()..sort(
            (first, second) => second.createdAt!.compareTo(first.createdAt!),
          ))
        : const <TechnicianTask>[];
    final remaining = filter == null
        ? matchingJobs.where((task) => task.createdAt == null)
        : matchingJobs;
    final visible = [
      ...datedJobs,
      ...remaining.where(TaskFilter.urgent.matches),
      ...remaining.where((task) => !TaskFilter.urgent.matches(task)),
    ];
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        const TechnicianPageTitle('Công việc kỹ thuật'),
        const SizedBox(height: 10),
        _buildFilters(),
        const SizedBox(height: 10),
        if (loading && loadFailure == null)
          const LinearProgressIndicator()
        else if (online && isConnectionFailure(loadFailure))
          TextButton(
            onPressed: refreshing ? null : onRefresh,
            child: const Text('Chưa tải được công việc. Thử lại'),
          )
        else if (loadFailure == null && visible.isEmpty)
          const EmptyStateCard(
            title: 'Không có công việc trong mục này',
            message: 'Công việc phù hợp sẽ xuất hiện tại đây khi trạng thái được cập nhật.',
          ),
        for (final task in visible)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TechnicianTaskCard(
              task: task,
              now: now,
              onChanged: onChanged,
            ),
          ),
      ],
    );
    final refresh = onRefresh;
    if (refresh == null) return list;
    return Stack(
      children: [
        RefreshIndicator(onRefresh: refresh, child: list),
        Positioned.fill(
          child: ConnectionStatusNotice(
            active: active,
            loadFailure: loadFailure,
            loadErrorTitle: 'Chưa tải được công việc',
            hasCachedData: visible.isNotEmpty,
            reconnecting: refreshing,
            onRetry: refresh,
          ),
        ),
      ],
    );
  }

  Widget _buildFilters() => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: AppColors.border)),
    ),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (urgentJobs.isNotEmpty)
            Expanded(
              child: _buildFilter(TaskFilter.urgent, 'Gấp', showCount: true),
            ),
          Expanded(child: _buildFilter(null, 'Tất cả')),
          Expanded(
            child: _buildFilter(TaskFilter.pending, 'Cần làm', showCount: true),
          ),
          Expanded(child: _buildFilter(TaskFilter.active, 'Đang xử lý')),
          Expanded(child: _buildFilter(TaskFilter.completed, 'Hoàn tất')),
        ],
      ),
    ),
  );

  Widget _buildFilter(
    TaskFilter? option,
    String label, {
    bool showCount = false,
  }) {
    final selected = option == filter;
    final urgent = option == TaskFilter.urgent;
    const urgentColor = Color(0xFFC12820);
    final color = urgent
        ? urgentColor
        : selected
        ? AppColors.primary
        : AppColors.textMuted;
    final count = showCount && option != null
        ? jobs.where(option.matches).length
        : null;
    return Semantics(
      selected: selected,
      child: InkWell(
        onTap: () => onFilter(option),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? color : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 10),
            child: Center(
              child: Wrap(
                spacing: 3,
                runSpacing: 3,
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (urgent)
                    const Icon(
                      Icons.local_fire_department_outlined,
                      size: 14,
                      color: urgentColor,
                    ),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: color,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  if (count != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: urgent
                            ? const Color(0xFFFCE8E6)
                            : const Color(0xFFE0F0F0),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$count',
                        style: TextStyle(fontSize: 10, color: color),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
