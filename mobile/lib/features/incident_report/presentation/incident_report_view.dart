import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/core/realtime/foreground_realtime_refresh.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/booking/data/asset_catalog.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/features/incident_report/controllers/incident_history_cubit.dart';
import 'package:uth_room_booking/features/incident_report/data/incident_report_store.dart';
import 'package:uth_room_booking/features/incident_report/models/incident_report.dart';
import 'package:uth_room_booking/features/incident_report/widgets/incident_report_connection.dart';
import 'package:uth_room_booking/features/incident_report/widgets/incident_report_details_sheet.dart';
import 'package:uth_room_booking/features/incident_report/widgets/incident_report_form.dart';
import 'package:uth_room_booking/features/incident_report/widgets/incident_report_history.dart';
import 'package:uth_room_booking/features/technician/data/incident_queue.dart';
import 'package:uth_room_booking/shared/widgets/pill_tabs.dart';

class IncidentReportView extends StatefulWidget {
  const IncidentReportView({
    super.key,
    required this.name,
    required this.id,
    required this.role,
    required this.queue,
    this.avatar,
    this.rooms,
    this.equipment,
    this.store,
    this.loadCourses,
    this.active = true,
    this.draft,
    this.onDraftSubmitted,
  });

  factory IncidentReportView.fromCatalog({
    required AssetCatalog? catalog,
    required String name,
    required String id,
    required UserRole role,
    required IncidentQueue? queue,
    ImageProvider? avatar,
    IncidentReportStore? store,
    Future<List<CourseSection>> Function()? loadCourses,
    bool active = true,
    IncidentReportDraft? draft,
    VoidCallback? onDraftSubmitted,
  }) => IncidentReportView(
    name: name,
    id: id,
    role: role,
    queue: queue,
    avatar: avatar,
    store: store,
    loadCourses: loadCourses,
    active: active,
    draft: draft,
    onDraftSubmitted: onDraftSubmitted,
    rooms: catalog?.rooms
        .where(
          (room) =>
              room.slots.any((slot) => slot != SlotStatus.maintenance) &&
              (role != UserRole.teacher ||
                  !catalog.roomsUnavailableToTeachers.contains(
                    room.bookingKey,
                  )),
        )
        .map(
          (room) => (
            id: room.id,
            name: room.name,
            detail: room.detail.split(' · ').first,
          ),
        ),
    equipment: catalog?.equipment.map(
      (device) => (id: device.id, name: device.name, detail: device.detail),
    ),
  );

  final String name;
  final String id;
  final UserRole role;
  final IncidentQueue? queue;
  final ImageProvider? avatar;
  final Iterable<IncidentAssetOption>? rooms;
  final Iterable<IncidentAssetOption>? equipment;
  final IncidentReportStore? store;
  final Future<List<CourseSection>> Function()? loadCourses;
  final bool active;
  final IncidentReportDraft? draft;
  final VoidCallback? onDraftSubmitted;

  @override
  State<IncidentReportView> createState() => _IncidentReportViewState();
}

class _IncidentReportViewState extends State<IncidentReportView> {
  ReportOwner get _owner => reportOwner(widget.role, widget.id);
  late bool _showHistory =
      widget.store == null &&
      (widget.queue?.reportsFor(_owner).isNotEmpty ?? false);
  final _history = IncidentHistoryCubit();
  ForegroundRealtimeRefresh? _historyRealtime;

  void _watchHistory() {
    _historyRealtime?.dispose();
    _historyRealtime = widget.active && _showHistory
        ? widget.store?.watchChanges(() => _refreshHistory(silent: true))
        : null;
  }

  @override
  void dispose() {
    _historyRealtime?.dispose();
    _history.close();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant IncidentReportView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.draft, oldWidget.draft) && widget.draft != null) {
      _showHistory = false;
      _watchHistory();
    }
    if (widget.active != oldWidget.active || widget.store != oldWidget.store) {
      _watchHistory();
      if (widget.active && _showHistory) _refreshHistory();
    }
  }

  Future<void> _refreshHistory({bool silent = false}) =>
      _history.refresh(widget.store, silent: silent);

  Future<IncidentReport?> _submit(
    IncidentReport report,
    ValueChanged<bool> onPhotoUploadChanged,
  ) async {
    if (widget.store case final store?) {
      return _history.submit(store, report, onPhotoUploadChanged);
    }
    final queue = widget.queue;
    if (queue == null) return null;
    queue.submit(_owner, report, widget.name);
    return report;
  }

  void _showSentReport(IncidentReport report) {
    setState(() => _showHistory = true);
    if (widget.store != null && widget.draft != null) {
      widget.onDraftSubmitted?.call();
    }
    _watchHistory();
    if (widget.active && ModalRoute.isCurrentOf(context) == true) {
      _showReport(report);
    }
    _refreshHistory();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: PillTabs<bool>(
          options: const {false: 'Tạo báo cáo', true: 'Báo cáo của tôi'},
          selected: _showHistory,
          onSelected: (showHistory) {
            if (_showHistory == showHistory) return;
            FocusScope.of(context).unfocus();
            setState(() => _showHistory = showHistory);
            _watchHistory();
            if (showHistory) _refreshHistory();
          },
        ),
      ),
      Expanded(
        child: IndexedStack(
          index: _showHistory ? 1 : 0,
          children: [
            IncidentReportConnection(
              active: widget.active && !_showHistory && widget.store != null,
              builder: (offline) => IncidentReportForm(
                key: ObjectKey(widget.draft),
                draft: widget.draft,
                loadCourses: widget.loadCourses,
                avatar: widget.avatar,
                name: widget.name,
                id: widget.id,
                role: widget.role,
                offline: offline,
                rooms: widget.rooms,
                equipment: widget.equipment,
                nextReportId: () =>
                    widget.store == null ? (widget.queue?.nextId ?? 0) : 0,
                onSubmitted: _submit,
                onSent: _showSentReport,
              ),
            ),
            _buildHistory(),
          ],
        ),
      ),
    ],
  );

  Widget _buildHistory() =>
      BlocBuilder<IncidentHistoryCubit, IncidentHistoryState>(
        bloc: _history,
        builder: (_, state) => _buildHistoryContent(state),
      );

  Widget _buildHistoryContent(IncidentHistoryState state) {
    final live = widget.store != null;
    return Column(
      children: [
        if (state.loading) const LinearProgressIndicator(),
        if (state.message case final message?)
          TextButton(onPressed: _refreshHistory, child: Text(message)),
        Expanded(
          child: IncidentReportHistory(
            reports: live
                ? state.reports.values.map((entry) => entry.report).toList()
                : (widget.queue?.reportsFor(_owner) ?? []),
            statusFor: (report) => live
                ? state.reports[report.id]!.status
                : widget.queue!.progressFor(_owner, report).status,
            onOpen: _showReport,
            onRefresh: live ? _refreshHistory : null,
          ),
        ),
      ],
    );
  }

  Future<void> _showReport(IncidentReport report) async {
    final store = widget.store;
    final saved = _history.state.reports[report.id];
    if (store != null && saved == null) return;
    final progress = saved == null
        ? widget.queue!.progressFor(_owner, report)
        : (status: saved.status, updatedAt: saved.updatedAt);
    final evidence = saved?.hasPhoto == true
        ? store?.loadPhoto(saved!.id).catchError((Object _) => null)
        : null;
    final shouldCancel = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) =>
          BlocSelector<
            IncidentHistoryCubit,
            IncidentHistoryState,
            StoredIncidentReport?
          >(
            bloc: _history,
            selector: (state) => state.reports[report.id] ?? saved,
            builder: (_, current) => IncidentReportDetailsSheet(
              report: report,
              status: current?.status ?? progress.status,
              canCancel:
                  current?.canCancel ??
                  progress.status == IncidentStatus.pending,
              updatedAt: current?.updatedAt ?? progress.updatedAt,
              evidence: evidence,
            ),
          ),
    );
    if (!mounted) return;
    if (shouldCancel != true) return;
    if (store == null) {
      setState(() => widget.queue?.cancel(_owner, report));
      return;
    }
    await _history.cancel(store, saved!.id);
  }
}
