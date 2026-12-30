import 'package:flutter/material.dart';
import 'package:uth_room_booking/features/ai_chat/controllers/chat_voice_input.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_surface.dart';

class ChatVoiceSheet extends StatefulWidget {
  const ChatVoiceSheet({super.key});

  @override
  State<ChatVoiceSheet> createState() => _ChatVoiceSheetState();
}

class _ChatVoiceSheetState extends State<ChatVoiceSheet> {
  final _soundLevel = ValueNotifier<double>(0);
  late final _voice = ChatVoiceInput(
    onSoundLevel: (level) => _soundLevel.value = (level / 10).clamp(0.0, 1.0),
    onError: (message) {
      if (mounted) setState(() => _error = message);
    },
    onListening: () {
      if (mounted && _holding) setState(() => _listening = true);
    },
    onTranscript: (text, isFinal) {
      if (!mounted || !_holding) return;
      setState(() {
        _transcript = text;
        _recognitionEnded = isFinal;
      });
    },
  );
  int? _pointer;
  bool _holding = false;
  bool _listening = false;
  bool _recognitionEnded = false;
  bool _finishing = false;
  String _transcript = '';
  String? _error;

  void _start() {
    if (_holding || _finishing) return;
    _soundLevel.value = 0;
    setState(() {
      _holding = true;
      _listening = false;
      _recognitionEnded = false;
      _transcript = '';
      _error = null;
    });
    _voice.start();
  }

  Future<void> _release({bool cancelled = false}) async {
    if (!_holding || _finishing) return;
    _pointer = null;
    setState(() {
      _holding = false;
      _finishing = true;
    });
    if (cancelled) {
      await _voice.cancel();
      if (mounted) setState(() => _finishing = false);
      return;
    }
    final result = await _voice.finish();
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (result != null) {
      Navigator.pop(context, result);
      return;
    }
    setState(() {
      _finishing = false;
      _error ??= 'Mình chưa nghe rõ. Bạn giữ nút và nói lại nhé.';
    });
  }

  @override
  void dispose() {
    _voice.dispose();
    _soundLevel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = _finishing
        ? 'Đang nhận diện…'
        : _recognitionEnded && _holding
        ? (_transcript.isEmpty
              ? 'Đã ngừng nghe · Thả để thử lại'
              : 'Đã ngừng nghe · Thả để xem lại')
        : _listening && _holding
        ? 'Đang nghe · Thả để gửi'
        : _holding
        ? 'Đang mở micro…'
        : 'Giữ để nói';
    final showWaves =
        _holding &&
        _listening &&
        !_recognitionEnded &&
        !MediaQuery.disableAnimationsOf(context);
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [Color(0xFFFEFEFE), Color(0xFFEEF7FB), Color(0xFFAAD6DC)],
          stops: [0, .55, 1],
        ),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(24, 15, 24, 60),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Nhập bằng giọng nói',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(color: ChatSurface.ink),
                  ),
                ),
                IconButton(
                  tooltip: 'Đóng bảng micro',
                  color: ChatSurface.action,
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            Flexible(
              child: Center(
                heightFactor: 1,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Semantics(
                        button: true,
                        enabled: !_finishing,
                        label: label,
                        hint: _holding ? 'Chạm để gửi' : 'Chạm để bắt đầu nói',
                        onTap: _finishing
                            ? null
                            : () {
                                if (_holding) {
                                  _release();
                                } else {
                                  _start();
                                }
                              },
                        child: Listener(
                          onPointerDown: (event) {
                            if (_holding || _finishing) return;
                            _pointer = event.pointer;
                            _start();
                          },
                          onPointerUp: (event) {
                            if (event.pointer == _pointer) _release();
                          },
                          onPointerCancel: (event) {
                            if (event.pointer == _pointer) {
                              _release(cancelled: true);
                            }
                          },
                          child: CustomPaint(
                            painter: showWaves
                                ? _VoiceWaves(_soundLevel)
                                : null,
                            child: Container(
                              width: 104,
                              height: 104,
                              decoration: const BoxDecoration(
                                gradient: ChatSurface.primary,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: _finishing
                                  ? const SizedBox.square(
                                      dimension: 26,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.mic_rounded,
                                      color: Colors.white,
                                      size: 42,
                                    ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        label,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      if (_holding && _transcript.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            _transcript,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      if (_error case final message?)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(message, textAlign: TextAlign.center),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VoiceWaves extends CustomPainter {
  _VoiceWaves(this.level) : super(repaint: level);

  final ValueNotifier<double> level;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    for (var ring = 1; ring <= 3; ring++) {
      final paint = Paint()
        ..color = ChatSurface.action.withValues(
          alpha: (.33 - ring * .065) * (.45 + .55 * level.value),
        )
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4;
      final gap = ring * (1.6 + 2.2 * level.value);
      canvas.drawCircle(center, radius + gap, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _VoiceWaves oldDelegate) =>
      oldDelegate.level != level;
}
