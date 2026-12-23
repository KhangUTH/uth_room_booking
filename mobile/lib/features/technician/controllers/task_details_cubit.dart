import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/features/technician/models/technician_task.dart';

typedef TaskDetailsState = ({bool available, TaskStatus status});

class TaskDetailsCubit extends Cubit<TaskDetailsState> {
  TaskDetailsCubit(this.task) : super((available: true, status: task.status));

  final TechnicianTask task;
  bool _refreshing = false;

  Future<void> refresh() async {
    if (_refreshing || isClosed) return;
    _refreshing = true;
    try {
      final available = await task.refreshStatus();
      if (!isClosed) emit((available: available, status: task.status));
    } catch (_) {
      // Keep the current task while the connection is unavailable.
    } finally {
      _refreshing = false;
    }
  }

  Future<bool> advance() async {
    final updated = await task.advance();
    if (updated && !isClosed) {
      emit((available: state.available, status: task.status));
    }
    return updated;
  }
}
