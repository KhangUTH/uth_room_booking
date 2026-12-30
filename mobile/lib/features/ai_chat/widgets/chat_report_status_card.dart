import 'package:flutter/material.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/incident_report/models/incident_report.dart';
import 'package:uth_room_booking/features/incident_report/widgets/incident_report_labels.dart';
import 'package:uth_room_booking/features/incident_report/widgets/incident_report_progress.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

class ChatReportStatusCard extends StatelessWidget {
  const ChatReportStatusCard({
    super.key,
    required this.report,
    required this.onOpen,
  });

  final ChatReportStatus report;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final code = report.number.toString().padLeft(4, '0');
    final statusColor = switch (report.status) {
      IncidentStatus.pending => const Color(0xFF805300),
      IncidentStatus.cancelled => Theme.of(context).colorScheme.error,
      _ => AppColors.primary,
    };
    final statusBackground = switch (report.status) {
      IncidentStatus.pending => const Color(0xFFFFF0CA),
      IncidentStatus.cancelled => Theme.of(context).colorScheme.errorContainer,
      _ => AppColors.chatTint,
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD6E6E7)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                Text('Mã báo cáo #SC-$code', style: text.labelSmall),
                Text(
                  report.title,
                  style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: statusBackground,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    child: Wrap(
                      spacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Icon(report.status.icon, size: 13, color: statusColor),
                        Text(
                          report.status.label,
                          style: text.labelSmall?.copyWith(color: statusColor),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (report.status != IncidentStatus.cancelled)
              _panel(
                IncidentReportProgress(status: report.status, compact: true),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Expanded(
                  child: _fact(
                    context,
                    Icons.location_on_outlined,
                    'Vị trí / đối tượng',
                    report.asset.isEmpty ? 'Chưa xác định' : report.asset,
                  ),
                ),
                Expanded(
                  child: _fact(
                    context,
                    Icons.schedule,
                    'Thời gian gửi',
                    formatIncidentDateTime(context, report.submittedAt),
                  ),
                ),
              ],
            ),
            if (onOpen != null)
              Text('Trạng thái tại lúc tra cứu', style: text.labelSmall),
            if (onOpen != null)
              FilledButton(
                onPressed: onOpen,
                child: const Text('Xem chi tiết'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _panel(Widget child) => Container(
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: const Color(0xFFF0F6F5),
      border: Border.all(color: const Color(0xFFD6E6E7)),
      borderRadius: BorderRadius.circular(10),
    ),
    child: child,
  );

  Widget _fact(
    BuildContext context,
    IconData icon,
    String label,
    String value,
  ) {
    final text = Theme.of(context).textTheme;
    return _panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 3,
        children: [
          Wrap(
            spacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(icon, size: 12),
              Text(label, style: text.labelSmall),
            ],
          ),
          Text(
            value,
            style: text.labelSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
