import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/core/platform/app_permissions.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/features/incident_report/controllers/incident_submission_cubit.dart';
import 'package:uth_room_booking/features/incident_report/models/incident_report.dart';
import 'package:uth_room_booking/features/incident_report/widgets/incident_inline_menu.dart';
import 'package:uth_room_booking/features/incident_report/widgets/incident_photo_field.dart';
import 'package:uth_room_booking/features/incident_report/widgets/incident_photo_picker.dart';
import 'package:uth_room_booking/features/incident_report/widgets/incident_report_controls.dart';
import 'package:uth_room_booking/features/incident_report/widgets/incident_report_labels.dart';
import 'package:uth_room_booking/features/incident_report/widgets/incident_reporter_card.dart';
import 'package:uth_room_booking/shared/widgets/animated_status_label.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

const _line = Color(0xFFD6E6E7);
const _muted = Color(0xFF526E74);

enum _IncidentType {
  room('Phòng máy', Icons.desktop_windows_outlined),
  equipment('Thiết bị', Icons.devices_other_outlined);

  const _IncidentType(this.label, this.icon);

  final String label;
  final IconData icon;
}

class IncidentReportForm extends StatefulWidget {
  const IncidentReportForm({
    super.key,
    required this.name,
    required this.id,
    required this.role,
    required this.nextReportId,
    required this.onSubmitted,
    required this.onSent,
    required this.offline,
    this.avatar,
    this.rooms,
    this.equipment,
    this.loadCourses,
    this.draft,
  });

  final String name;
  final String id;
  final UserRole role;
  final int Function() nextReportId;
  final Future<IncidentReport?> Function(IncidentReport, ValueChanged<bool>)
  onSubmitted;
  final ValueChanged<IncidentReport> onSent;
  final bool offline;
  final ImageProvider? avatar;
  final Iterable<IncidentAssetOption>? rooms;
  final Iterable<IncidentAssetOption>? equipment;
  final Future<List<CourseSection>> Function()? loadCourses;
  final IncidentReportDraft? draft;

  @override
  State<IncidentReportForm> createState() => _IncidentReportFormState();
}

class _IncidentReportFormState extends State<IncidentReportForm> {
  late Uint8List? _photo = widget.draft?.photo;
  late String? _draftDescription = widget.draft?.description;
  bool _pickingPhotos = false;
  final _submission = IncidentSubmissionCubit();
  bool get _submitting => _submission.state.submitting;

  @override
  void dispose() {
    _submission.close();
    super.dispose();
  }

  var _formKey = GlobalKey<FormState>();
  String _title = '';
  String _description = '';
  String _course = '';
  late Future<List<CourseSection>> _courses =
      widget.loadCourses?.call() ?? Future.value(const <CourseSection>[]);
  _IncidentType _type = _IncidentType.room;
  bool _needsTeachingSupport = false;
  IncidentAssetOption? _asset;
  bool _assetMenuOpen = false;
  bool _courseMenuOpen = false;

  bool get _isTeachingRoom =>
      widget.role == UserRole.teacher && _type == _IncidentType.room;

  Iterable<IncidentAssetOption> get _assets => switch (_type) {
    _IncidentType.room => widget.rooms ?? const [],
    _IncidentType.equipment => widget.equipment ?? const [],
  };

  InputDecoration _input({String? hint}) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _line),
    );
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: _muted, fontSize: 13),
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: border,
      enabledBorder: border,
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _addPhoto() async {
    if (_pickingPhotos) return;
    setState(() => _pickingPhotos = true);
    try {
      final photo = await pickIncidentPhoto(context);
      if (mounted && photo != null) setState(() => _photo = photo);
    } on PlatformException catch (error) {
      if (!mounted) return;
      if (error.code == 'camera_access_denied' ||
          error.code == 'camera_access_restricted') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Camera chưa được cấp quyền.'),
            action: SnackBarAction(
              label: 'Cài đặt',
              onPressed: () => AppPermissions.openSettings(),
            ),
          ),
        );
      } else {
        _showMessage('Không thể mở camera hoặc thư viện ảnh.');
      }
    } on Exception {
      if (mounted) _showMessage('Không thể thêm ảnh. Vui lòng thử lại.');
    } finally {
      if (mounted) setState(() => _pickingPhotos = false);
    }
  }

  Future<void> _submit() async {
    if (_submitting || _pickingPhotos || widget.offline) return;
    final form = _formKey.currentState!;
    final asset = _asset;
    if (!form.validate() || asset == null) return;
    form.save();
    FocusScope.of(context).unfocus();
    final report = (
      id: widget.nextReportId(),
      title: _title,
      description: _description,
      type: _type.label,
      asset: asset.name,
      assetId: asset.id,
      course: _isTeachingRoom ? _course : '',
      needsSupport: _isTeachingRoom && _needsTeachingSupport,
      submittedAt: DateTime.now(),
      photos: List<Uint8List>.unmodifiable([?_photo]),
    );
    final sent = await _submission.submit(report, widget.onSubmitted);
    if (mounted && sent != null) _finishSend(sent);
  }

  void _finishSend(IncidentReport sent) {
    setState(() {
      _formKey = GlobalKey<FormState>();
      _type = _IncidentType.room;
      _asset = null;
      _assetMenuOpen = false;
      _courseMenuOpen = false;
      _course = '';
      _needsTeachingSupport = false;
      _photo = null;
      _draftDescription = null;
    });
    widget.onSent(sent);
  }

  String? _requiredText(String? value, String message) =>
      value == null || value.trim().isEmpty ? message : null;

  String _courseLabel(CourseSection course) =>
      '${course.code} · ${course.name}';

  Widget _buildCourseField() => FutureBuilder<List<CourseSection>>(
    future: _courses,
    builder: (context, snapshot) {
      final courses = snapshot.data ?? const <CourseSection>[];
      final hint = snapshot.connectionState == ConnectionState.waiting
          ? 'Đang tải lớp học phần...'
          : snapshot.hasError
          ? 'Không tải được lớp học phần'
          : courses.isEmpty
          ? 'Chưa được phân công lớp học phần'
          : 'Chọn lớp học phần';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FormField<CourseSection>(
            onSaved: (course) =>
                _course = course == null ? '' : _courseLabel(course),
            builder: (field) => IncidentInlineMenu(
              decoration: _input(),
              triggerKey: const ValueKey('incident-course-menu'),
              field: field,
              options: courses,
              hint: hint,
              labelFor: _courseLabel,
              expanded: _courseMenuOpen,
              onToggle: () => setState(() {
                _courseMenuOpen = !_courseMenuOpen;
                _assetMenuOpen = false;
              }),
              onSelected: (_) => setState(() => _courseMenuOpen = false),
            ),
          ),
          if (snapshot.hasError)
            TextButton(
              onPressed: () {
                final request = widget.loadCourses?.call();
                if (request == null) return;
                setState(() {
                  _courses = request;
                });
              },
              child: const Text('Tải lại lớp học phần'),
            ),
        ],
      );
    },
  );

  IconData _assetIcon(String? name) => switch (_type) {
    _IncidentType.room when name?.toLowerCase().contains('thư viện') == true =>
      Icons.local_library_outlined,
    _ => _type.icon,
  };

  Widget _buildAssetField(
    List<IncidentAssetOption> assets,
  ) => FormField<IncidentAssetOption>(
    key: ValueKey(_type),
    initialValue: _asset,
    autovalidateMode: AutovalidateMode.onUserInteractionIfError,
    validator: (asset) =>
        assets.contains(asset) ? null : 'Vui lòng chọn vị trí hoặc đối tượng',
    builder: (field) => IncidentInlineMenu(
      decoration: _input(),
      triggerKey: const ValueKey('incident-asset-menu'),
      field: field,
      options: assets,
      hint: _type == _IncidentType.room ? 'Chọn phòng máy' : 'Chọn thiết bị',
      labelFor: (asset) => asset.name,
      expanded: _assetMenuOpen,
      iconFor: (asset) => _assetIcon(asset?.name),
      detailFor: (asset) => asset.detail,
      onToggle: () => setState(() {
        _assetMenuOpen = !_assetMenuOpen;
        _courseMenuOpen = false;
      }),
      onSelected: (asset) => setState(() {
        _asset = asset;
        _assetMenuOpen = false;
      }),
    ),
  );

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<IncidentSubmissionCubit, IncidentSubmissionState>(
        bloc: _submission,
        builder: (_, submission) => _buildForm(submission),
      );

  Widget _buildForm(IncidentSubmissionState submission) {
    final assets = _assets.toList();
    return AbsorbPointer(
      absorbing: _submitting,
      child: Form(
        key: _formKey,
        onChanged: () {
          _submission.clearError();
        },
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              IncidentReporterCard(
                avatar: widget.avatar,
                name: widget.name,
                id: widget.id,
                role: widget.role,
              ),
              const IncidentFieldTitle('Loại sự cố'),
              Row(
                children: [
                  for (final type in _IncidentType.values) ...[
                    if (type != _IncidentType.values.first)
                      const SizedBox(width: 8),
                    Expanded(
                      child: IncidentTypeOption(
                        selected: _type == type,
                        icon: type.icon,
                        label: type.label,
                        onPressed: () => _selectType(type),
                      ),
                    ),
                  ],
                ],
              ),
              const IncidentFieldTitle('Vị trí / đối tượng'),
              _buildAssetField(assets),
              if (_isTeachingRoom) ...[
                const IncidentFieldTitle('Lớp học phần đang dạy'),
                _buildCourseField(),
              ],
              const IncidentFieldTitle('Tiêu đề'),
              TextFormField(
                decoration: _input(hint: 'Tóm tắt sự cố'),
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                textInputAction: TextInputAction.next,
                onSaved: (value) => _title = value!.trim(),
                validator: (value) =>
                    _requiredText(value, 'Vui lòng nhập tiêu đề'),
              ),
              const IncidentFieldTitle('Mô tả chi tiết'),
              TextFormField(
                minLines: 3,
                maxLines: 5,
                initialValue: _draftDescription,
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                onSaved: (value) => _description = value!.trim(),
                decoration: _input(
                  hint: 'Mô tả hiện tượng, các bước dẫn đến lỗi…',
                ),
                validator: (value) =>
                    _requiredText(value, 'Vui lòng mô tả sự cố'),
              ),
              IncidentPhotoField(
                photo: _photo,
                uploading: submission.uploading,
                onPick: _pickingPhotos ? null : _addPhoto,
                onRemove: _pickingPhotos
                    ? null
                    : () => setState(() => _photo = null),
              ),
              if (_isTeachingRoom) ...[
                const SizedBox(height: 16),
                IncidentTeachingSupportSwitch(
                  enabled: _needsTeachingSupport,
                  onChanged: (value) =>
                      setState(() => _needsTeachingSupport = value),
                ),
              ],
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: FilledButton.icon(
                  onPressed: _pickingPhotos || _submitting || widget.offline
                      ? null
                      : _submit,
                  icon: const Icon(Icons.send_outlined, size: 18),
                  label: _submitting
                      ? const AnimatedStatusLabel('Đang gửi')
                      : const Text('Gửi báo cáo'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
              if (submission.error case final error? when !widget.offline)
                Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _selectType(_IncidentType type) {
    if (_type == type) return;
    setState(() {
      _type = type;
      _asset = null;
      _assetMenuOpen = false;
      _courseMenuOpen = false;
      _course = '';
      _needsTeachingSupport = false;
    });
  }
}
