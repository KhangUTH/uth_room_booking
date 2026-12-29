import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/core/realtime/foreground_realtime_refresh.dart';
import 'package:uth_room_booking/features/technician/data/incident_queue.dart';
import 'package:uth_room_booking/features/technician/data/technician_incident_store.dart';
import 'package:uth_room_booking/features/technician/models/technician_task.dart';

typedef TechnicianWorkState = ({
  List<TechnicianTask> jobs,
  bool loading,
  bool refreshing,
  Object? loadFailure,
});

class TechnicianWorkController extends Cubit<TechnicianWorkState> {
  TechnicianWorkController({
    required this.store,
    required this.queue,
    this.initialJobs = const [],
  }) : super((
         jobs: const [],
         loading: false,
         refreshing: false,
         loadFailure: null,
       )) {
    _publish();
  }

  final TechnicianIncidentStore? store;
  final IncidentQueue? queue;
  final List<TechnicianTask> initialJobs;
  List<TechnicianTask> _liveJobs = [];
  bool _loading = false;
  Object? _loadFailure;
  bool _refreshing = false;
  ForegroundRealtimeRefresh? _realtime;
  int _revision = 0;

  bool get loading => _loading;
  Object? get loadFailure => _loadFailure;
  bool get refreshing => _refreshing;
  List<TechnicianTask> get jobs =>
      store == null ? [...?queue?.tasks, ...initialJobs] : _liveJobs;

  void _publish() {
    emit((
      jobs: List.unmodifiable(jobs),
      loading: loading,
      refreshing: refreshing,
      loadFailure: loadFailure,
    ));
  }

  void start({
    required bool Function() isWorkVisible,
    void Function()? onAssetsChanged,
  }) {
    if (store == null) return;
    unawaited(refresh());
    _realtime ??= store?.watchChanges(() {
      onAssetsChanged?.call();
      _revision++;
      return refresh(silent: true);
    }, isVisible: isWorkVisible);
  }

  Future<void> refresh({bool silent = false}) async {
    final source = store;
    if (source == null || isClosed || _refreshing) return;
    _refreshing = true;
    _loading = !silent;
    if (!silent || _loadFailure != null) _publish();
    try {
      while (!isClosed) {
        final revision = _revision;
        try {
          final jobs = await source.jobs();
          if (isClosed) return;
          if (revision != _revision) continue;
          _liveJobs = jobs;
          _loadFailure = null;
        } catch (error) {
          if (isClosed) return;
          if (revision != _revision) continue;
          _loadFailure = error;
        }
        break;
      }
    } finally {
      _refreshing = false;
      _loading = false;
      if (!isClosed) _publish();
    }
  }

  void taskChanged() {
    if (isClosed) return;
    _revision++;
    if (store == null || _loading) _publish();
    refresh();
  }

  @override
  Future<void> close() {
    _realtime?.dispose();
    return super.close();
  }
}
