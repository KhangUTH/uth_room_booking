import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/features/technician/controllers/task_details_cubit.dart';
import 'package:uth_room_booking/features/technician/models/technician_task.dart';
import 'package:uth_room_booking/features/technician/widgets/technician_panel.dart';
import 'package:uth_room_booking/features/technician/widgets/technician_task_overview.dart';
import 'package:uth_room_booking/shared/widgets/evidence_photos.dart';
import 'package:uth_room_booking/theme/app_colors.dart';
import 'package:uth_room_booking/theme/app_text_sizes.dart';

class TaskDetailsPage extends StatefulWidget {
  final TechnicianTask task;
  final VoidCallback onChanged;

  const TaskDetailsPage({
    super.key,
    required this.task,
    required this.onChanged,
  });

  @override
  State<TaskDetailsPage> createState() => _TaskDetailsPageState();
}

class _TaskDetailsPageState extends State<TaskDetailsPage> {
  TechnicianTask get task => widget.task;

  late final _evidence = task.loadEvidence?.call();
  Timer? _timer;
  late final _details = TaskDetailsCubit(task);

  @override
  void initState() {
    super.initState();
    if (task.loadStatus != null) {
      _timer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
    }
  }

  void _refresh() {
    if (ModalRoute.isCurrentOf(context) == true &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      _details.refresh();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _details.close();
    super.dispose();
  }

  Future<void> _advance() async {
    final accepting = task.status == TaskStatus.pending;
    try {
      if (!await _details.advance() || !mounted) return;
    } on TechnicianTaskUnavailable {
      if (!mounted) return;
      widget.onChanged();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Công việc đã thay đổi. Danh sách đang được cập nhật.'),
        ),
      );
      if (ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
      return;
    } catch (_) {
      if (mounted) {
        widget.onChanged();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không thể cập nhật công việc. Vui lòng thử lại.'),
          ),
        );
      }
      return;
    }
    widget.onChanged();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('Đã cập nhật: ${task.status.label}')),
      );
    if (accepting) {
      Navigator.of(context).pop();
    }
  }

  Widget _evidencePhotos() {
    final request = _evidence;
    if (request == null) return _photos(task.evidence);
    return FutureBuilder(
      future: request,
      builder: (_, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return const Text('Không tải được ảnh minh chứng.');
        }
        return _photos(snapshot.requireData);
      },
    );
  }

  Widget _photos(List<Uint8List> photos) => photos.isEmpty
      ? const Text(
          'Không có ảnh minh chứng được đính kèm.',
          style: TextStyle(color: AppColors.textMuted),
        )
      : EvidencePhotos(photos: photos);

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<TaskDetailsCubit, TaskDetailsState>(
        bloc: _details,
        builder: (_, details) => _buildDetails(details),
      );

  Widget _buildDetails(TaskDetailsState details) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        flexibleSpace: const DecoratedBox(
          decoration: BoxDecoration(gradient: AppColors.appBarGradient),
        ),
        centerTitle: false,
        backgroundColor: AppColors.appBar,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('Chi tiết công việc'),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          children: [
            Center(
              child: Image.asset(
                'assets/images/logo/logo.jpg',
                height: 40,
                fit: BoxFit.contain,
                color: AppColors.background,
                colorBlendMode: BlendMode.multiply,
                semanticLabel: 'Logo Trường Đại học Giao thông Vận tải TP.HCM',
              ),
            ),
            const SizedBox(height: 12),
            TechnicianTaskOverview(task: task),
            if (!details.available) const Text('Công việc không còn khả dụng.'),
            const SizedBox(height: 12),
            _TaskDetailsSection(
              icon: Icons.description_outlined,
              title: 'Mô tả sự cố',
              child: Text(task.description),
            ),
            const SizedBox(height: 12),
            _TaskDetailsSection(
              icon: Icons.photo_library_outlined,
              title: 'Hình ảnh minh chứng',
              child: _evidencePhotos(),
            ),
          ],
        ),
      ),
      bottomNavigationBar:
          !details.available || task.status == TaskStatus.completed
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    onPressed: _advance,
                    child: Text(switch (task.status) {
                      TaskStatus.pending => 'Nhận việc',
                      _ => 'Hoàn tất công việc',
                    }),
                  ),
                ),
              ),
            ),
    );
  }
}

class _TaskDetailsSection extends StatelessWidget {
  const _TaskDetailsSection({
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => TechnicianPanel(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Row(
            spacing: 8,
            children: [
              Icon(icon, size: 18, color: AppColors.primary),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: AppTextSizes.section,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          child,
        ],
      ),
    ),
  );
}
