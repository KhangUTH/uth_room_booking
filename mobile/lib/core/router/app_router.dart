import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uth_room_booking/core/router/app_route.dart';
import 'package:uth_room_booking/features/ai_chat/data/chat_history_store.dart';
import 'package:uth_room_booking/features/ai_chat/data/gemini_chat_repository.dart';
import 'package:uth_room_booking/features/auth/data/auth_store.dart';
import 'package:uth_room_booking/features/auth/data/remembered_session_storage.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/auth/presentation/login_page.dart';
import 'package:uth_room_booking/features/booking/data/asset_catalog.dart';
import 'package:uth_room_booking/features/booking/data/booking_store.dart';
import 'package:uth_room_booking/features/equipment/presentation/device_list_page.dart';
import 'package:uth_room_booking/features/incident_report/data/incident_report_store.dart';
import 'package:uth_room_booking/features/notifications/data/notice_store.dart';
import 'package:uth_room_booking/features/notifications/presentation/notifications_view.dart';
import 'package:uth_room_booking/features/profile/data/profile_avatar_storage.dart';
import 'package:uth_room_booking/features/profile/data/profile_contact_store.dart';
import 'package:uth_room_booking/features/profile/presentation/app_permissions_page.dart';
import 'package:uth_room_booking/features/room/presentation/room_list_page.dart';
import 'package:uth_room_booking/features/splash/presentation/splash_screen.dart';
import 'package:uth_room_booking/features/technician/controllers/maintenance_proposal_controller.dart';
import 'package:uth_room_booking/features/technician/data/incident_queue.dart';
import 'package:uth_room_booking/features/technician/data/technician_incident_store.dart';
import 'package:uth_room_booking/features/technician/presentation/task_details_page.dart';
import 'package:uth_room_booking/features/technician/presentation/task_evidence_page.dart';
import 'package:uth_room_booking/shared/layouts/main_shell.dart';
import 'package:uth_room_booking/shared/layouts/shell_catalog_content.dart';

abstract final class AppRouter {
  static Route<void> onGenerateRoute(
    RouteSettings settings, {
    ShellCatalogController? catalogController,
    IncidentQueue? incidentQueue,
    ShellInitialData Function(UserRole)? initialData,
    SupabaseClient? supabase,
    RememberedSessionStorage? sessionStorage,
    Future<void>? initialPermissions,
  }) {
    if (settings.name == AppRoute.home &&
        supabase != null &&
        supabase.auth.currentSession == null) {
      return MaterialPageRoute<void>(
        settings: const RouteSettings(name: AppRoute.login),
        builder: (_) =>
            LoginPage(supabase: supabase, sessionStorage: sessionStorage),
      );
    }
    final page = switch ((settings.name, settings.arguments)) {
      (AppRoute.splash, _) => SplashScreen(
        initialPermissions: initialPermissions,
        restoreSession: supabase == null
            ? null
            : () => restoreRememberedLogin(supabase),
      ),
      (AppRoute.login, _) => LoginPage(
        supabase: supabase,
        sessionStorage: sessionStorage,
      ),
      (AppRoute.home, HomeRouteArgs args) => MainShell(
        catalogController: catalogController,
        name: args.name,
        id: args.id,
        role: args.role,
        chatHistoryStore: switch ((supabase, supabase?.auth.currentUser?.id)) {
          (final client?, final userId?) => ChatHistoryStore(client, userId),
          _ => null,
        },
        connectChat: supabase == null
            ? null
            : (local) =>
                  GeminiChatRepository(supabase, local, toolRole: args.role),
        loadCatalog: supabase == null ? null : () => loadAssetCatalog(supabase),
        bookingStore: supabase == null
            ? null
            : BookingStore(
                supabase,
                studentGroups: args.role == UserRole.student,
              ),
        noticeStore: supabase == null
            ? null
            : NoticeStore(
                supabase,
                pushPreferenceKey: NoticeStore.pushKey(args.role.name, args.id),
              ),
        technicianIncidentStore:
            supabase != null && args.role == UserRole.technician
            ? TechnicianIncidentStore(supabase)
            : null,
        maintenanceController:
            supabase != null && args.role == UserRole.technician
            ? MaintenanceProposalController(client: supabase)
            : null,
        faculty: args.faculty,
        incidentQueue: incidentQueue,
        initialData: initialData?.call(args.role) ?? const ShellInitialData(),
        incidentStore: switch ((supabase, supabase?.auth.currentUser?.id)) {
          (final client?, final userId?) => IncidentReportStore(client, userId),
          _ => null,
        },
        onSignOut: supabase == null
            ? null
            : () => signOutFromApp(supabase, sessionStorage: sessionStorage),
        accountEmail: supabase?.auth.currentUser?.email,
        contactStore: switch ((supabase, supabase?.auth.currentUser?.id)) {
          (final client?, final userId?) => ProfileContactStore(client, userId),
          _ => null,
        },
        avatarStorage: switch ((supabase, supabase?.auth.currentUser?.id)) {
          (final client?, final userId?) => ProfileAvatarStorage(
            client,
            userId,
          ),
          _ => null,
        },
      ),
      (AppRoute.rooms, _) => RoomListPage(
        controller: catalogController,
        catalog: supabase == null || supabase.auth.currentSession == null
            ? null
            : () => loadAssetCatalog(supabase),
      ),
      (AppRoute.equipment, _) => DeviceListPage(
        catalog: supabase == null || supabase.auth.currentSession == null
            ? null
            : () => loadAssetCatalog(supabase),
      ),
      (AppRoute.appPermissions, _) => const AppPermissionsPage(),
      (AppRoute.notifications, NotificationsRouteArgs args) =>
        NotificationsView(
          read: args.read,
          saved: args.saved,
          notices: args.notices,
          store: args.store,
          bookingStore: args.bookingStore,
          incidentStore: args.incidentStore,
          technicianStore: args.technicianStore,
          maintenanceController: args.maintenanceController,
          initialNoticeId: args.initialNoticeId,
        ),
      (AppRoute.technicianTask, TechnicianTaskRouteArgs args) =>
        TaskDetailsPage(task: args.task, onChanged: args.onChanged),
      (AppRoute.taskEvidence, TaskEvidenceRouteArgs image) => TaskEvidencePage(
        image: image,
      ),
      _ => const Scaffold(
        body: Center(child: Text('Không thể mở màn hình này.')),
      ),
    };

    return MaterialPageRoute<void>(settings: settings, builder: (_) => page);
  }
}
