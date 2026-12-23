import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/incident_report/models/incident_report.dart';
import 'package:uth_room_booking/features/technician/models/technician_task.dart';

typedef ReportOwner = ({UserRole role, String id});

ReportOwner reportOwner(UserRole role, String loginId) {
  final id = loginId.trim().toLowerCase();
  const schoolDomain = '@ut.edu.vn';
  return (
    role: role,
    id: id.endsWith(schoolDomain) && id.length > schoolDomain.length
        ? id.substring(0, id.length - schoolDomain.length)
        : id,
  );
}

abstract interface class IncidentQueue {
  int get nextId;
  Iterable<TechnicianTask> get tasks;
  List<IncidentReport> reportsFor(ReportOwner owner);
  void submit(ReportOwner owner, IncidentReport report, String reporter);
  ({IncidentStatus status, DateTime? updatedAt}) progressFor(
    ReportOwner owner,
    IncidentReport report,
  );
  void cancel(ReportOwner owner, IncidentReport report);
}
