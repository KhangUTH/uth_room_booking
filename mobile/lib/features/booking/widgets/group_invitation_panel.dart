import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

Uri groupInvitationUrl(String code) =>
    Uri.https('uth-lab-invite.netlify.app', '/').replace(fragment: code);

class GroupInvitationPanel extends StatefulWidget {
  const GroupInvitationPanel({
    super.key,
    required this.group,
    required this.onCancel,
    required this.onSimulateMember,
    required this.onViewMine,
    required this.onEnded,
    required this.onEquipment,
    this.demo = true,
    this.status = BookingStatus.collectingMembers,
    this.isLeader = true,
    this.busy = false,
  });

  final GroupInvitation group;
  final VoidCallback? onCancel;
  final VoidCallback? onSimulateMember;
  final VoidCallback onViewMine;
  final VoidCallback onEnded;
  final VoidCallback? onEquipment;
  final bool demo;
  final BookingStatus status;
  final bool isLeader;
  final bool busy;

  @override
  State<GroupInvitationPanel> createState() => _GroupInvitationPanelState();
}

class _GroupInvitationPanelState extends State<GroupInvitationPanel> {
  static const _ink = Color(0xFF103E45);
  static const _teal = Color(0xFF0B5D65);
  static const _border = Color(0xFFD0E6E8);
  static const _danger = Color(0xFFD64545);

  bool _copied = false;
  Timer? _copyResetTimer;

  Future<void> _copyCode() async {
    final code = widget.group.code;
    try {
      await Clipboard.setData(ClipboardData(text: code));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Không thể sao chép mã. Thử lại.')),
        );
      }
      return;
    }
    if (!mounted || widget.group.code != code) return;
    _copyResetTimer?.cancel();
    setState(() => _copied = true);
    _copyResetTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  void _shareLink() {
    final box = context.findRenderObject() as RenderBox?;
    SharePlus.instance.share(
      ShareParams(
        text: groupInvitationUrl(widget.group.code).toString(),
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  Widget _header(
    String remaining, {
    required bool collecting,
    required bool urgent,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              const Text(
                'MÃ MỜI NHÓM',
                style: TextStyle(
                  color: _teal,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: .5,
                ),
              ),
              Text(
                '${widget.group.asset.name} · Ca ${widget.group.slot.index + 1}',
                style: const TextStyle(
                  color: _ink,
                  fontSize: 18,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        if (collecting)
          DecoratedBox(
            decoration: BoxDecoration(
              color: urgent ? const Color(0xFFFFE8E8) : const Color(0xFFFFF3DE),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Text(
                'Còn $remaining',
                style: TextStyle(
                  color: urgent ? _danger : const Color(0xFFB86C03),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant GroupInvitationPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.group.code != widget.group.code) {
      _copyResetTimer?.cancel();
      _copied = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _copyResetTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    final inactive =
        widget.status == BookingStatus.cancelled ||
        widget.status == BookingStatus.expired ||
        widget.status == BookingStatus.rejected;
    final complete = group.joined == group.count && !inactive;
    final milliseconds = group.expiresAt
        .difference(DateTime.now())
        .inMilliseconds;
    final seconds = ((milliseconds + 999) ~/ 1000).clamp(0, 900);
    final remaining =
        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    if (inactive || (!complete && seconds == 0)) {
      if (ModalRoute.isCurrentOf(context) == true && !widget.busy) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onEnded();
        });
      }
      return const SizedBox.shrink();
    }
    final progress = (group.joined / group.count).clamp(0.0, 1.0).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        _header(remaining, collecting: !complete, urgent: seconds <= 180),
        if (widget.demo)
          const Text(
            'Dữ liệu demo',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        if (complete) ...[
          const Icon(
            Icons.check_circle_outline,
            size: 64,
            color: AppColors.primary,
          ),
          const Text(
            'Đã đủ thành viên',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          Text(
            '${group.count}/${group.count} sinh viên · ${widget.status == BookingStatus.approved ? 'Đã duyệt' : 'Chờ duyệt'}',
            textAlign: TextAlign.center,
          ),
          FilledButton(
            onPressed: widget.onViewMine,
            child: const Text('Xem trong Của tôi'),
          ),
          if (widget.onEquipment != null)
            OutlinedButton.icon(
              onPressed: widget.onEquipment,
              icon: const Icon(Icons.add),
              label: Text('Mượn thêm thiết bị cho Ca ${group.slot.index + 1}'),
            ),
        ] else ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  'Đã vào: ${group.joined} / ${group.count} sinh viên',
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${(progress * 100).round()}%',
                style: const TextStyle(
                  color: _teal,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          LinearProgressIndicator(
            value: progress,
            minHeight: 7,
            color: _teal,
            backgroundColor: const Color(0xFFE0EFEF),
            borderRadius: BorderRadius.circular(8),
          ),
          if (widget.isLeader) ...[
            LayoutBuilder(
              builder: (context, constraints) {
                final qrSize = (constraints.maxWidth * .74)
                    .clamp(0.0, 260.0)
                    .toDouble();
                return Center(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: _border),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: QrImageView(
                      data: 'uthlab://join?code=${group.code}',
                      size: qrSize,
                      backgroundColor: Colors.white,
                      eyeStyle: const QrEyeStyle(
                        eyeShape: QrEyeShape.square,
                        color: _ink,
                      ),
                      dataModuleStyle: const QrDataModuleStyle(
                        dataModuleShape: QrDataModuleShape.square,
                        color: _ink,
                      ),
                    ),
                  ),
                );
              },
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFF3F8F8),
                border: Border.all(color: _border),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      group.code,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 3,
                      ),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: _copyCode,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _teal,
                      side: const BorderSide(color: _teal),
                      backgroundColor: _copied
                          ? AppColors.feedbackBackground
                          : Colors.white,
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    child: AnimatedSwitcher(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      child: Text(
                        _copied ? 'Đã sao chép' : 'Sao chép',
                        key: ValueKey(_copied),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: _shareLink,
                    style: FilledButton.styleFrom(
                      backgroundColor: _teal,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Text('Chia sẻ liên kết'),
                  ),
                ),
                if (widget.onCancel != null)
                  Expanded(
                    child: OutlinedButton(
                      onPressed: widget.busy ? null : widget.onCancel,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _danger,
                        side: const BorderSide(color: Color(0xFFF1BFC1)),
                        minimumSize: const Size(0, 42),
                        padding: const EdgeInsets.symmetric(horizontal: 7),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: const Text('Hủy giữ chỗ'),
                    ),
                  ),
              ],
            ),
          ],
          const Text(
            'Vuốt đóng chỉ tạm ẩn · Mở lại trong tab Của tôi',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textMuted, fontSize: 11),
          ),
          if (widget.onSimulateMember != null)
            TextButton(
              onPressed: widget.onSimulateMember,
              child: const Text('Mô phỏng thêm thành viên'),
            ),
        ],
      ],
    );
  }
}
