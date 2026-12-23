import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/features/incident_report/data/incident_report_store.dart';
import 'package:uth_room_booking/features/incident_report/models/incident_report.dart';

typedef IncidentHistoryState = ({
  Map<int, StoredIncidentReport> reports,
  bool loading,
  String? message,
});

class IncidentHistoryCubit extends Cubit<IncidentHistoryState> {
  IncidentHistoryCubit()
    : super((reports: const {}, loading: false, message: null));

  int _request = 0;
  ({String id, List<Object?> fields})? _submission;
  bool _submitting = false;

  Future<void> refresh(
    IncidentReportStore? store, {
    bool silent = false,
  }) async {
    if (store == null || isClosed) return;
    final request = ++_request;
    if (!silent) emit((reports: state.reports, loading: true, message: null));
    try {
      final reports = await store.history();
      if (isClosed || request != _request) return;
      emit((
        reports: Map.unmodifiable({
          for (final item in reports) item.report.id: item,
        }),
        loading: false,
        message: null,
      ));
    } catch (_) {
      if (isClosed || request != _request) return;
      emit((
        reports: state.reports,
        loading: false,
        message: silent ? state.message : 'Không tải được báo cáo. Thử lại.',
      ));
    }
  }

  void _remember(StoredIncidentReport item) {
    if (isClosed) return;
    _request++;
    final id = item.report.id;
    final reports = state.reports.containsKey(id)
        ? {...state.reports, id: item}
        : {id: item, ...state.reports};
    emit((reports: Map.unmodifiable(reports), loading: false, message: null));
  }

  Future<IncidentReport?> submit(
    IncidentReportStore store,
    IncidentReport report,
    void Function(bool) onPhotoUploadChanged,
  ) async {
    if (_submitting || isClosed) return null;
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
    _submitting = true;
    try {
      final saved = await store.submit(
        id,
        report,
        onPhotoUploadChanged: onPhotoUploadChanged,
      );
      _submission = null;
      _remember(saved);
      return saved.report;
    } finally {
      _submitting = false;
    }
  }

  Future<void> cancel(IncidentReportStore store, String id) async {
    try {
      _remember(await store.cancel(id));
    } catch (_) {
      await refresh(store);
      if (isClosed) return;
      emit((
        reports: state.reports,
        loading: false,
        message: 'Không thể hủy báo cáo. Kiểm tra trạng thái rồi thử lại.',
      ));
    }
  }
}
