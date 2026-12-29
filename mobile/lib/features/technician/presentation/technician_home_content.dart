import 'package:flutter/material.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/features/notifications/models/app_notice.dart';
import 'package:uth_room_booking/features/technician/controllers/maintenance_proposal_controller.dart';
import 'package:uth_room_booking/features/technician/models/task_filter.dart';
import 'package:uth_room_booking/features/technician/controllers/technician_work_controller.dart';
import 'package:uth_room_booking/features/technician/presentation/maintenance_proposals_page.dart';
import 'package:uth_room_booking/features/technician/presentation/technician_assets_page.dart';
import 'package:uth_room_booking/features/technician/presentation/technician_dashboard.dart';
import 'package:uth_room_booking/shared/layouts/shell_catalog_content.dart';

class TechnicianHomeContent extends StatelessWidget {
  const TechnicianHomeContent({
    super.key,
    required this.work,
    required this.notices,
    required this.catalog,
    required this.refreshCatalog,
    required this.showAssets,
    required this.showMaintenance,
    required this.maintenance,
    required this.maintenanceAsset,
    required this.onWork,
    required this.onNotifications,
    required this.onAssets,
    required this.onMaintenance,
  });

  final TechnicianWorkState work;
  final List<AppNotice>? notices;
  final ShellCatalogController catalog;
  final bool refreshCatalog;
  final bool showAssets;
  final bool showMaintenance;
  final MaintenanceProposalController maintenance;
  final BookingAsset? maintenanceAsset;
  final ValueChanged<TaskFilter?> onWork;
  final VoidCallback onNotifications;
  final VoidCallback onAssets;
  final void Function({BookingAsset? asset}) onMaintenance;

  @override
  Widget build(BuildContext context) => IndexedStack(
    index: (showAssets ? 1 : 0) + (showMaintenance ? 1 : 0),
    children: [
      TechnicianDashboard(
        work: work,
        notices: notices,
        onWork: onWork,
        onNotifications: onNotifications,
        onAssets: onAssets,
        onMaintenance: onMaintenance,
      ),
      if (showAssets)
        catalog.content(
          (assets) => TechnicianAssetsPage(
            onAsset: (asset) => onMaintenance(asset: asset),
            catalog: assets,
            onRefresh: refreshCatalog ? catalog.reload : null,
          ),
        ),
      if (showMaintenance)
        catalog.content(
          (assets) => MaintenanceProposalsPage(
            controller: maintenance,
            initialAsset: maintenanceAsset,
            catalog: assets,
          ),
        ),
    ],
  );
}
