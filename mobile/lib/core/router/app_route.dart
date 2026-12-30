import 'dart:typed_data';

import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/booking/data/booking_store.dart';
import 'package:uth_room_booking/features/incident_report/data/incident_report_store.dart';
import 'package:uth_room_booking/features/notifications/data/notice_store.dart';
import 'package:uth_room_booking/features/notifications/models/app_notice.dart';
import 'package:uth_room_booking/features/technician/controllers/maintenance_proposal_controller.dart';
import 'package:uth_room_booking/features/technician/data/technician_incident_store.dart';
import 'package:uth_room_booking/features/technician/models/technician_task.dart';

abstract final class AppRoute {
  static const splash = '/';
  static const login = '/login';
  static const home = '/home';
  static const rooms = '/rooms';
  static const equipment = '/equipment';
  static const notifications = '/notifications';
  static const appPermissions = '/profile/permissions';
  static const technicianTask = '/technician/task';
  static const taskEvidence = '/technician/task/evidence';
}

typedef HomeRouteArgs = ({
  String name,
  String id,
  UserRole role,
  String? faculty,
});

typedef NotificationsRouteArgs = ({
  Set<int> read,
  Set<int> saved,
  List<AppNotice> notices,
  NoticeStore? store,
  BookingStore? bookingStore,
  IncidentReportStore? incidentStore,
  TechnicianIncidentStore? technicianStore,
  MaintenanceProposalController? maintenanceController,
  int? initialNoticeId,
});

typedef TechnicianTaskRouteArgs = ({
  TechnicianTask task,
  void Function() onChanged,
});

typedef TaskEvidenceRouteArgs = Uint8List;
