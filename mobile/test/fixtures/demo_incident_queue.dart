import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/incident_report/models/incident_report.dart';
import 'package:uth_room_booking/features/technician/data/incident_queue.dart';
import 'package:uth_room_booking/features/technician/models/technician_task.dart';

/// Shares report history and work status across demo logins.
class DemoIncidentQueue implements IncidentQueue {
  final _reports = <ReportOwner, Map<IncidentReport, TechnicianTask?>>{};
  var _nextId = 1;

  @override
  int get nextId => _nextId;

  @override
  Iterable<TechnicianTask> get tasks =>
      _reports.values.expand((reports) => reports.values.nonNulls);

  @override
  List<IncidentReport> reportsFor(ReportOwner owner) {
    final reports = _reports[owner];
    if (reports == null) return [];
    final newestFirst = reports.entries.toList().reversed;
    return [
      for (final entry in newestFirst)
        if (entry.value?.status == TaskStatus.inProgress) entry.key,
      for (final entry in newestFirst)
        if (entry.value?.status != TaskStatus.inProgress) entry.key,
    ];
  }

  @override
  void submit(ReportOwner owner, IncidentReport report, String reporter) {
    final urgent = owner.role == UserRole.teacher && report.needsSupport;
    final submitted = report.submittedAt;
    final reports = _reports.putIfAbsent(owner, () => {});
    reports[report] = TechnicianTask(
      title: report.title,
      location: report.asset,
      description: report.description,
      evidence: report.photos,
      reporter: report.course.isEmpty
          ? reporter
          : '$reporter · ${report.course}',
      createdAt: submitted,
      scheduledAt: urgent
          ? DateTime(submitted.year, submitted.month, submitted.day, 23, 59)
          : null,
      isUrgent: urgent,
    );
    _nextId++;
  }

  @override
  ({IncidentStatus status, DateTime? updatedAt}) progressFor(
    ReportOwner owner,
    IncidentReport report,
  ) {
    final task = _reports[owner]?[report];
    return (
      status: switch (task?.status) {
        TaskStatus.pending => IncidentStatus.pending,
        TaskStatus.inProgress => IncidentStatus.inProgress,
        TaskStatus.completed => IncidentStatus.completed,
        null => IncidentStatus.cancelled,
      },
      updatedAt: task?.statusUpdatedAt,
    );
  }

  @override
  void cancel(ReportOwner owner, IncidentReport report) {
    final reports = _reports[owner];
    if (reports?[report]?.status == TaskStatus.pending) {
      reports![report] = null;
    }
  }
}
