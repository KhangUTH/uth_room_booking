import 'package:flutter/material.dart';
import 'package:uth_room_booking/features/incident_report/models/incident_report.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

const _line = Color(0xFFD6E6E7);
const _muted = Color(0xFF526E74);

class IncidentReportProgress extends StatelessWidget {
  const IncidentReportProgress({
    super.key,
    required this.status,
    this.compact = false,
  });

  final IncidentStatus status;
  final bool compact;
  static const _steps = [
    IncidentStatus.pending,
    IncidentStatus.inProgress,
    IncidentStatus.completed,
  ];

  @override
  Widget build(BuildContext context) {
    final currentStep = _steps.indexOf(status);
    return Stack(
      children: [
        const Positioned(
          left: 44,
          right: 44,
          top: 12,
          child: Divider(height: 1, thickness: 1, color: _line),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (index, step) in _steps.indexed)
              Expanded(
                child: Column(
                  spacing: 5,
                  children: [
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: index <= currentStep
                          ? AppColors.primary
                          : const Color(0xFFF2F7F7),
                      foregroundColor: index <= currentStep
                          ? Colors.white
                          : _muted,
                      child: Icon(
                        index < currentStep ? Icons.check : step.icon,
                        size: 14,
                      ),
                    ),
                    if (!compact || step == status)
                      Text(
                        step.label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: index <= currentStep
                              ? AppColors.primary
                              : _muted,
                          fontSize: 11,
                          fontWeight: step == status
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
