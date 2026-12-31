import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:uth_room_booking/features/booking/controllers/booking_controller.dart';
import 'package:uth_room_booking/core/platform/app_permissions.dart';
import 'package:uth_room_booking/features/booking/controllers/group_invite_cubit.dart';
import 'package:uth_room_booking/features/booking/data/group_booking_errors.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/features/booking/widgets/group_invite_preview_panel.dart';
import 'package:uth_room_booking/shared/widgets/dashed_rounded_border.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

const _ink = Color(0xFF103E45);
const _teal = Color(0xFF0B5D65);
const _border = Color(0xFFC7E0E5);

Future<void> showGroupJoinSheet(
  BuildContext context, {
  String? initialCode,
  Future<GroupInvitePreview> Function(String)? preview,
  BookingController? bookings,
  Future<String> Function(String)? join,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  enableDrag: false,
  useSafeArea: true,
  backgroundColor: Colors.white,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (_) => _GroupJoinSheet(
    join: join,
    initialCode: initialCode,
    preview: preview,
    bookings: bookings,
  ),
);

class _GroupJoinSheet extends StatefulWidget {
  const _GroupJoinSheet({
    this.join,
    this.initialCode,
    this.preview,
    this.bookings,
  });
  final Future<GroupInvitePreview> Function(String)? preview;
  final BookingController? bookings;
  final String? initialCode;
  final Future<String> Function(String)? join;

  @override
  State<_GroupJoinSheet> createState() => _GroupJoinSheetState();
}

class _GroupJoinSheetState extends State<_GroupJoinSheet> {
  final _input = TextEditingController();
  String? _joinedId;
  String? _code;
  GroupInvitePreview? _details;
  bool _loadingPreview = false;
  Timer? _timer;
  DateTime? _deadline;
  int _version = 0;
  bool _checking = false;
  late final AppLifecycleListener _lifecycle;

  void _stopWatching() {
    _version++;
    _timer?.cancel();
    _timer = null;
    _checking = false;
  }

  bool get _expired => _deadline?.isAfter(DateTime.now()) == false;

  void _expire() {
    _stopWatching();
    setState(() {
      _details = null;
      _error = expiredGroupInvite;
    });
  }

  void _watch() {
    if (_timer != null ||
        _details == null ||
        _joining ||
        _error != null ||
        _joinedId != null) {
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_expired) {
        _expire();
        return;
      }
      setState(() {});
      if (timer.tick % 5 == 0) unawaited(_recheck());
    });
  }

  Future<void> _recheck() async {
    if (_details == null ||
        _checking ||
        _joining ||
        _joinedId != null ||
        _error != null) {
      return;
    }
    if (_expired) {
      _expire();
      return;
    }
    _checking = true;
    final version = _version;
    final started = DateTime.now();
    try {
      final fresh = await widget.preview!(_code!);
      if (!mounted || version != _version) return;
      final end = started.add(fresh.remaining);
      if (end.isBefore(_deadline!)) _deadline = end;
      if (_expired) {
        _expire();
      } else {
        setState(() => _details = fresh);
      }
    } catch (error) {
      if (!mounted || version != _version) return;
      _stopWatching();
      setState(() => _error = error);
    } finally {
      if (version == _version) _checking = false;
    }
  }

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: _stopWatching,
      onResume: () {
        _watch();
        unawaited(_recheck());
      },
    );
    if (widget.initialCode case final code?) _loadPreview(code);
  }

  Future<void> _loadPreview(String code) async {
    if (_loadingPreview || _joining) return;
    _stopWatching();
    final started = DateTime.now();
    if (!RegExp(r'^[A-Z0-9]{6}$').hasMatch(code)) {
      setState(() => _error = 'Nhập mã mời 6 ký tự.');
      return;
    }
    if (_input.text.isNotEmpty) FocusScope.of(context).unfocus();
    setState(() {
      _code = code;
      _loadingPreview = true;
      _details = null;
      _error = null;
    });
    try {
      final details = await widget.preview!(code);
      if (!mounted) return;
      _deadline = started.add(details.remaining);
      if (_expired) {
        _expire();
      } else {
        setState(() => _details = details);
        _watch();
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loadingPreview = false);
    }
  }

  void _submitCode() {
    if (widget.join == null) {
      _join();
    } else {
      _loadPreview(_input.text.trim().toUpperCase());
    }
  }

  bool _refreshing = false;
  bool _joining = false;
  bool _checkingCamera = false;
  bool _cameraDenied = false;
  Object? _error;

  void _enterAnotherCode() {
    _input.clear();
    setState(() {
      _code = null;
      _details = null;
      _error = null;
      _cameraDenied = false;
    });
  }

  static final _codeFormatters = <TextInputFormatter>[
    FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
    TextInputFormatter.withFunction((oldValue, newValue) {
      final uppercase = newValue.text.toUpperCase();
      return uppercase == newValue.text
          ? newValue
          : newValue.copyWith(text: uppercase);
    }),
  ];

  Future<void> _retryHistory() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await widget.bookings!.refreshHistory();
    } catch (_) {
      // The pending message remains visible until the joined booking arrives.
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  void dispose() {
    _stopWatching();
    _lifecycle.dispose();
    _input.dispose();
    super.dispose();
  }

  Future<void> _openCamera() async {
    if (_joining || _checkingCamera) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _checkingCamera = true;
      _cameraDenied = false;
    });
    try {
      if (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        final statuses = await AppPermissions.readStatuses();
        if (!mounted) return;
        if (statuses['camera'] != 'granted') {
          setState(() => _cameraDenied = true);
          return;
        }
      }
      if (!mounted) return;
      final code = await Navigator.of(context).push<String>(
        MaterialPageRoute(builder: (_) => const _GroupQrScannerPage()),
      );
      if (!mounted || code == null) return;
      setState(() {
        _input.text = code;
        _error = null;
      });
      if (widget.join != null) await _loadPreview(code);
    } finally {
      if (mounted) setState(() => _checkingCamera = false);
    }
  }

  Future<void> _join() async {
    if (_joining || _checkingCamera) return;
    if (widget.join != null && (_details == null || _error != null)) return;
    if (_expired) {
      _expire();
      return;
    }
    _stopWatching();
    final code = _code ?? _input.text.trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{6}$').hasMatch(code)) {
      setState(() => _error = 'Nhập mã mời 6 ký tự.');
      return;
    }
    if (_input.text.isNotEmpty) FocusScope.of(context).unfocus();
    setState(() {
      _joining = true;
      _error = null;
    });
    try {
      final id = await widget.join?.call(code);
      if (mounted) setState(() => _joinedId = id ?? 'demo');
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  ButtonStyle get _joinButtonStyle => FilledButton.styleFrom(
    backgroundColor: _teal,
    foregroundColor: Colors.white,
    minimumSize: const Size.fromHeight(44),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
    textStyle: Theme.of(context).textTheme.labelLarge
        ?.copyWith(fontSize: 14, fontWeight: FontWeight.w700),
  );

  Widget _header() => Row(
    spacing: 12,
    children: [
      DecoratedBox(
        decoration: BoxDecoration(
          gradient: AppColors.primaryGradient,
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [
            BoxShadow(
              color: Color(0x260A7A7D),
              blurRadius: 12,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: SizedBox.square(
          dimension: 48,
          child: IconButton(
            tooltip: 'Quét QR',
            color: Colors.white,
            disabledColor: Colors.white38,
            onPressed: _joining || _checkingCamera ? null : _openCamera,
            icon: const Icon(Icons.qr_code_scanner, size: 22),
          ),
        ),
      ),
      const Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 3,
          children: [
            Text(
              'THAM GIA NHÓM',
              style: TextStyle(
                color: _teal,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              'Nhập mã mời 6 ký tự',
              style: TextStyle(
                color: _ink,
                fontSize: 18,
                height: 1.2,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final content = SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _border,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (widget.join == null)
            const Text(
              'Dữ liệu demo',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          if (_joinedId case final id?) ...[
            const Icon(
              Icons.check_circle_outline,
              color: AppColors.primary,
              size: 48,
            ),
            const SizedBox(height: 10),
            Text(
              widget.join == null
                  ? 'Đã tham gia nhóm (mô phỏng)'
                  : 'Đã tham gia nhóm',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _ink,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (widget.bookings case final bookings?)
              BlocBuilder<BookingController, BookingState>(
                bloc: bookings,
                builder: (context, state) => bookings.hasBooking(id)
                    ? const SizedBox.shrink()
                    : Column(
                        children: [
                          const Text(
                            'Lịch chưa đồng bộ. Không cần tham gia lại.',
                            textAlign: TextAlign.center,
                          ),
                          TextButton(
                            onPressed: _refreshing ? null : _retryHistory,
                            child: Text(
                              _refreshing
                                  ? 'Đang tải lịch…'
                                  : 'Thử lại đồng bộ',
                            ),
                          ),
                        ],
                      ),
              ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              style: _joinButtonStyle,
              child: Text(
                widget.initialCode == null ? 'Xem trong Của tôi' : 'Đóng',
              ),
            ),
          ] else if (_code != null && isGroupUnavailable(_error)) ...[
            GroupInviteUnavailablePanel(
              code: _code!,
              message: bookingGroupError(_error!),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              style: _joinButtonStyle,
              child: const Text('Đóng'),
            ),
            TextButton(
              onPressed: _enterAnotherCode,
              child: const Text('Nhập mã khác'),
            ),
          ] else if (_code case final code?) ...[
            if (_error != null || _loadingPreview || _joining) ...[
              Text(
                'Lời mời nhóm · $code',
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
            ],
            if (_joining) ...[
              const Center(child: CircularProgressIndicator(color: _teal)),
              const SizedBox(height: 12),
              const Text('Đang tham gia nhóm…', textAlign: TextAlign.center),
            ] else if (_loadingPreview) ...[
              const Center(child: CircularProgressIndicator(color: _teal)),
              const Text('Đang kiểm tra mã mời…', textAlign: TextAlign.center),
            ] else if (_error == null && _details != null) ...[
              GroupInvitePreviewPanel(
                remaining: _deadline!.difference(DateTime.now()),
                code: code,
                details: _details!,
                onConfirm: _join,
              ),
            ] else ...[
              Text(bookingGroupError(_error!), textAlign: TextAlign.center),
              TextButton(
                onPressed: () => _loadPreview(code),
                child: const Text('Thử lại'),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                style: _joinButtonStyle,
                child: const Text('Đóng'),
              ),
            ],
          ] else ...[
            _header(),
            const SizedBox(height: 14),
            TextField(
              controller: _input,
              enabled: !_joining && !_checkingCamera,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              textAlign: TextAlign.center,
              maxLength: 6,
              style: const TextStyle(
                color: _ink,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: 3,
              ),
              inputFormatters: _codeFormatters,
              decoration: InputDecoration(
                hintText: 'ABC123',
                hintStyle: const TextStyle(
                  color: AppColors.hint,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 3,
                ),
                counterText: '',
                errorText: switch (_error) {
                  String message => message,
                  final error? => bookingGroupError(error),
                  null => null,
                },
                filled: true,
                fillColor: const Color(0xFFF8FAFA),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 14,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _teal, width: 1.5),
                ),
              ),
            ),
            if (_cameraDenied)
              TextButton(
                onPressed: () => AppPermissions.openSettings(),
                child: const Text('Cấp quyền camera trong Cài đặt'),
              ),
            const SizedBox(height: 12),
            CustomPaint(
              foregroundPainter: const DashedRoundedBorder(
                gradient: AppColors.primaryGradient,
                strokeWidth: 1.5,
                dashLength: 5,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: AppColors.primaryGradient.begin,
                    end: AppColors.primaryGradient.end,
                    colors: AppColors.primaryGradient.colors
                        .map((color) => color.withValues(alpha: .08))
                        .toList(),
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: TextButton.icon(
                  onPressed: _joining || _checkingCamera ? null : _openCamera,
                  icon: const Icon(Icons.qr_code_scanner, size: 19),
                  label: const Text('Quét QR'),
                  style: TextButton.styleFrom(
                    foregroundColor: _teal,
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _joining || _checkingCamera ? null : _submitCode,
              style: _joinButtonStyle,
              child: Text(
                _joining
                    ? 'Đang tham gia…'
                    : widget.join == null
                    ? 'Mô phỏng tham gia nhóm'
                    : 'Xem lời mời',
              ),
            ),
          ],
        ],
      ),
    );
    return PopScope(
      canPop: !_joining,
      child: SafeArea(
        top: false,
        child: Builder(
          builder: (context) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: content,
          ),
        ),
      ),
    );
  }
}

class _GroupQrScannerPage extends StatefulWidget {
  const _GroupQrScannerPage();

  @override
  State<_GroupQrScannerPage> createState() => _GroupQrScannerPageState();
}

class _GroupQrScannerPageState extends State<_GroupQrScannerPage> {
  bool _isHandlingScan = false;

  void _onDetect(BarcodeCapture capture) {
    if (_isHandlingScan ||
        !mounted ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    for (final barcode in capture.barcodes) {
      final code = groupCodeFromQr(barcode.rawValue);
      if (code == null) continue;
      _isHandlingScan = true;
      Navigator.of(context).pop(code);
      return;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    body: Stack(
      fit: StackFit.expand,
      children: [
        MobileScanner(
          onDetect: _onDetect,
          errorBuilder: (_, _) => const Center(
            child: Text(
              'Không thể mở camera',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ),
        IgnorePointer(
          child: LayoutBuilder(
            builder: (_, constraints) {
              final side = (constraints.biggest.shortestSide * .7)
                  .clamp(0.0, 300.0)
                  .toDouble();
              return Center(
                child: Semantics(
                  label: 'Khung căn mã QR',
                  child: SizedBox.square(
                    dimension: side,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.black54, width: 1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(1),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.white, width: 2.5),
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        SafeArea(
          child: Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: IconButton.filled(
                tooltip: 'Đóng quét QR',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.close_rounded),
                onPressed: () {
                  _isHandlingScan = true;
                  Navigator.of(context).pop();
                },
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
