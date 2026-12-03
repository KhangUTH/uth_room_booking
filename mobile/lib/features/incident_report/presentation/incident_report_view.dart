import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../../../core/realtime/foreground_realtime_refresh.dart';
import '../../../shared/widgets/pill_tabs.dart';
import '../../auth/models/user_role.dart';
import '../../booking/data/asset_catalog.dart';
import '../../booking/models/booking.dart';
import '../../technician/data/demo_incident_queue.dart';
import '../data/incident_report_store.dart';
import '../models/incident_report.dart';
import '../widgets/incident_report_details_sheet.dart';
import '../widgets/incident_report_form.dart';
import '../widgets/incident_report_history.dart';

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
    required DemoIncidentQueue queue,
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
  final DemoIncidentQueue queue;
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
  ReportOwner get _owner => demoReportOwner(widget.role, widget.id);
  late bool _showHistory =
      widget.store == null && widget.queue.reportsFor(_owner).isNotEmpty;
  final _reports = <int, StoredIncidentReport>{};
  ({String id, List<Object?> fields})? _submission;
  bool _submittingReport = false;
  String? _historyMessage;
  bool _loadingHistory = false;
  int _historyRequest = 0;
  ForegroundRealtimeRefresh? _historyRealtime;
  final _openReport = ValueNotifier<StoredIncidentReport?>(null);

  void _watchHistory() {
    _historyRealtime?.dispose();
    _historyRealtime = widget.active && _showHistory
        ? widget.store?.watchChanges(() => _refreshHistory(silent: true))
        : null;
  }

  @override
  void dispose() {
    _historyRealtime?.dispose();
    _openReport.dispose();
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

  Future<void> _refreshHistory({bool silent = false}) async {
    final store = widget.store;
    if (store == null) return;
    final request = ++_historyRequest;
    if (silent) {
      _loadingHistory = true;
    } else {
      setState(() {
        _loadingHistory = true;
        _historyMessage = null;
      });
    }
    try {
      final reports = await store.history();
      if (!mounted || request != _historyRequest) return;
      setState(() {
        _historyMessage = null;
        _reports
          ..clear()
          ..addEntries(reports.map((item) => MapEntry(item.report.id, item)));
      });
      if (_openReport.value case final open?) {
        _openReport.value = _reports[open.report.id] ?? open;
      }
    } catch (_) {
      if (!silent && mounted && request == _historyRequest) {
        setState(() => _historyMessage = 'Không tải được báo cáo. Thử lại.');
      }
    } finally {
      if (mounted && request == _historyRequest) {
        if (silent) {
          _loadingHistory = false;
        } else {
          setState(() => _loadingHistory = false);
        }
      }
    }
  }

  void _remember(StoredIncidentReport item) {
    _historyRequest++;
    _loadingHistory = false;
    _historyMessage = null;
    final id = item.report.id;
    if (_reports.containsKey(id)) {
      _reports[id] = item;
      return;
    }
    final previous = Map<int, StoredIncidentReport>.of(_reports);
    _reports
      ..clear()
      ..[id] = item
      ..addAll(previous);
  }

  Future<bool> _submit(
    IncidentReport report,
    ValueChanged<bool> onPhotoUploadChanged,
  ) async {
    final store = widget.store;
    if (store != null) {
      if (_submittingReport) return false;
      final draft = widget.draft;
      final fields = <Object?>[
        report.type,
        report.assetId ?? report.asset,
        report.title,
        report.description,
        report.course,
        report.needsSupport,
        ...report.photos,
      ];
      final previous = _submission;
      final id = previous != null && listEquals(previous.fields, fields)
          ? previous.id
          : store.newSubmissionId();
      _submission = (id: id, fields: fields);
      final StoredIncidentReport saved;
      _submittingReport = true;
      try {
        saved = await store.submit(
          id,
          report,
          onPhotoUploadChanged: onPhotoUploadChanged,
        );
      } on FormatException {
        rethrow;
      } catch (_) {
        return false;
      } finally {
        _submittingReport = false;
      }
      if (!mounted) return true;
      setState(() {
        _submission = null;
        _remember(saved);
        if (identical(draft, widget.draft)) _showHistory = true;
      });
      if (draft != null && identical(draft, widget.draft)) {
        widget.onDraftSubmitted?.call();
      }
      _watchHistory();
      if (widget.active && _showHistory) _showReport(saved.report);
      _refreshHistory();
      return true;
    }
    setState(() {
      widget.queue.submit(_owner, report, widget.name);
      _showHistory = true;
    });
    _showReport(report);
    return true;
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
            IncidentReportForm(
              key: ObjectKey(widget.draft),
              draft: widget.draft,
              loadCourses: widget.loadCourses,
              avatar: widget.avatar,
              name: widget.name,
              id: widget.id,
              role: widget.role,
              rooms: widget.rooms,
              equipment: widget.equipment,
              nextReportId: () =>
                  widget.store == null ? widget.queue.nextId : 0,
              onSubmitted: _submit,
            ),
            _buildHistory(),
          ],
        ),
      ),
    ],
  );

  Widget _buildHistory() {
    final live = widget.store != null;
    return Column(
      children: [
        if (_loadingHistory) const LinearProgressIndicator(),
        if (_historyMessage case final message?)
          TextButton(onPressed: _refreshHistory, child: Text(message)),
        Expanded(
          child: IncidentReportHistory(
            reports: live
                ? _reports.values.map((entry) => entry.report).toList()
                : widget.queue.reportsFor(_owner),
            statusFor: (report) => live
                ? _reports[report.id]!.status
                : widget.queue.progressFor(_owner, report).status,
            onOpen: _showReport,
            onRefresh: live ? _refreshHistory : null,
          ),
        ),
      ],
    );
  }

  Future<void> _showReport(IncidentReport report) async {
    final store = widget.store;
    final saved = _reports[report.id];
    if (store != null && saved == null) return;
    final progress = saved == null
        ? widget.queue.progressFor(_owner, report)
        : (status: saved.status, updatedAt: saved.updatedAt);
    final evidence = saved?.hasPhoto == true
        ? store?.loadPhoto(saved!.id).catchError((Object _) => null)
        : null;
    _openReport.value = saved;
    final shouldCancel = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => ValueListenableBuilder(
        valueListenable: _openReport,
        builder: (_, current, _) => IncidentReportDetailsSheet(
          report: report,
          status: current?.status ?? progress.status,
          canCancel:
              current?.canCancel ?? progress.status == IncidentStatus.pending,
          updatedAt: current?.updatedAt ?? progress.updatedAt,
          evidence: evidence,
        ),
      ),
    );
    if (!mounted) return;
    _openReport.value = null;
    if (shouldCancel != true) return;
    if (store == null) {
      setState(() => widget.queue.cancel(_owner, report));
      return;
    }
    try {
      final cancelled = await store.cancel(saved!.id);
      if (mounted) setState(() => _remember(cancelled));
    } catch (_) {
      if (!mounted) return;
      await _refreshHistory();
      if (mounted) {
        setState(
          () => _historyMessage =
              'Không thể hủy báo cáo. Kiểm tra trạng thái rồi thử lại.',
        );
      }
    }
  }
}
