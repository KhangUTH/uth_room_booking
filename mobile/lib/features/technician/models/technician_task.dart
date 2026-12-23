import 'dart:typed_data';

class TechnicianTaskUnavailable implements Exception {
  const TechnicianTaskUnavailable();
}

enum TaskStatus {
  pending('Chờ nhận'),
  inProgress('Đang xử lý'),
  completed('Đã hoàn tất');

  const TaskStatus(this.label);
  final String label;
}

class TechnicianTask {
  final String title;
  final String location;
  final String description;
  final String reporter;
  final DateTime? scheduledAt;
  final DateTime? createdAt;
  final bool isUrgent;
  final bool isMaintenance;
  final List<Uint8List> evidence;
  final Future<List<Uint8List>> Function()? loadEvidence;
  final Future<TaskStatus> Function(TaskStatus)? onAdvance;
  final Future<TaskStatus?> Function()? loadStatus;
  bool _advancing = false;
  TaskStatus _status;
  DateTime? _statusUpdatedAt;

  TaskStatus get status => _status;
  DateTime? get statusUpdatedAt => _statusUpdatedAt;

  TechnicianTask({
    required this.title,
    required this.location,
    required this.description,
    required this.reporter,
    required this.scheduledAt,
    this.createdAt,
    this.isUrgent = false,
    this.isMaintenance = false,
    this.evidence = const [],
    this.loadEvidence,
    this.onAdvance,
    this.loadStatus,
    this._status = TaskStatus.pending,
  });

  Future<bool> refreshStatus() async {
    final load = loadStatus;
    if (load == null || _advancing) return true;
    final previous = _status;
    final current = await load();
    if (_advancing || _status != previous) return true;
    if (current == null) return false;
    _status = current;
    return true;
  }

  Future<bool> advance() async {
    if (_advancing) return false;
    final next = switch (_status) {
      TaskStatus.pending => TaskStatus.inProgress,
      TaskStatus.inProgress => TaskStatus.completed,
      TaskStatus.completed => null,
    };
    if (next == null) return false;
    _advancing = true;
    try {
      final persist = onAdvance;
      _status = persist == null ? next : await persist(_status);
      _statusUpdatedAt = DateTime.now();
      return true;
    } finally {
      _advancing = false;
    }
  }
}
