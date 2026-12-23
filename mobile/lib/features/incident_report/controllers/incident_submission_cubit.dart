import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/features/incident_report/models/incident_report.dart';

typedef IncidentSubmissionState = ({
  bool submitting,
  bool uploading,
  String? error,
});

class IncidentSubmissionCubit extends Cubit<IncidentSubmissionState> {
  IncidentSubmissionCubit()
    : super((submitting: false, uploading: false, error: null));

  void clearError() {
    if (state.error != null) {
      emit((
        submitting: state.submitting,
        uploading: state.uploading,
        error: null,
      ));
    }
  }

  Future<IncidentReport?> submit(
    IncidentReport report,
    Future<IncidentReport?> Function(IncidentReport, void Function(bool)) send,
  ) async {
    if (isClosed || state.submitting) return null;
    emit((submitting: true, uploading: false, error: null));
    IncidentReport? sent;
    String? error;
    const failure = 'Không gửi được báo cáo. Vui lòng thử lại.';
    try {
      sent = await send(report, (uploading) {
        if (!isClosed && state.submitting) {
          emit((submitting: true, uploading: uploading, error: null));
        }
      });
      if (sent == null) error = failure;
    } catch (exception) {
      error = exception is FormatException ? exception.message : failure;
    } finally {
      if (!isClosed) emit((submitting: false, uploading: false, error: error));
    }
    return sent;
  }
}
