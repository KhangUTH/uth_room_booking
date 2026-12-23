import 'dart:async';

import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:uth_room_booking/features/ai_chat/models/booking_asset_mention.dart';

typedef ChatVoiceResult = ({String text, bool shouldSend});

class ChatVoiceInput {
  ChatVoiceInput({
    required this.onError,
    required this.onListening,
    required this.onTranscript,
    this.onSoundLevel,
  });

  final void Function(String) onError;
  final void Function() onListening;
  final void Function(String, bool) onTranscript;
  final void Function(double)? onSoundLevel;
  final _speech = SpeechToText();
  Future<bool>? _starting;
  Completer<void>? _finalResult;
  Timer? _readyTimer;
  SpeechErrorListener? _errorListener;
  String _words = '';
  bool _shouldSend = false;
  bool _released = false;
  bool _disposed = false;
  int _request = 0;

  static final _misheardNoon = RegExp(
    r'(?<![\p{L}\p{N}])((?:ca|buổi|buoi)\s+)(chưa|chua)(?![\p{L}\p{N}])',
    caseSensitive: false,
    unicode: true,
  );
  static final _noonContinuation = RegExp(
    r'^(?:$|(?:nay|mai|ngay|thu|chu nhat|thi sao|thi the nao|con phong|'
    r'con thiet bi|co phong|co thiet bi|cho nhom|ban hay)\b)',
  );
  static final _shiftLead = RegExp(
    r'(?:^| )(?:con|vay|(?:ngay |hom )?(?:mai|nay|mot|kia)|'
    r'cho (?:minh|toi|em) xem|(?:muon|can)(?: xem| dat| chon)?)$',
  );
  static final _bookingRequest = RegExp(
    r'\b(?:muon|can|xin) (?:dat|dang ky|chon|xem)\b',
  );
  static final _shiftLocation = RegExp(r'\b(?:vao|phong may|thiet bi)$');

  static String _correctNoon(String transcript) => transcript.replaceAllMapped(
    _misheardNoon,
    (match) {
      final before = normalizeBookingQuestion(
        transcript.substring(0, match.start),
      );
      final after = normalizeBookingQuestion(transcript.substring(match.end));
      final namesShift =
          before.isEmpty ||
          _shiftLead.hasMatch(before) ||
          (_shiftLocation.hasMatch(before) && _bookingRequest.hasMatch(before));
      if (!namesShift || !_noonContinuation.hasMatch(after)) return match[0]!;
      final word = match[2]!;
      final corrected = word[0] == 'C' ? 'Trưa' : 'trưa';
      return '${match[1]}$corrected';
    },
  );

  void start() {
    if (_starting != null || _disposed) return;
    _released = false;
    _words = '';
    _shouldSend = false;
    _finalResult = Completer<void>();
    _starting = _listen(++_request);
  }

  Future<bool> _listen(int request) async {
    bool canStart() => !_disposed && !_released && request == _request;
    try {
      final permitted = await _speech.hasPermission;
      if (!canStart()) return false;
      if (!permitted) {
        onError('Hãy cấp quyền micro và nhận dạng giọng nói trong Cài đặt.');
        return false;
      }
      final available = await _speech.initialize(
        finalTimeout: Duration.zero,
        options: [SpeechToText.androidNoBluetooth],
      );
      if (!canStart()) return false;
      if (!available) {
        onError('Dịch vụ nhận dạng giọng nói trên thiết bị chưa sẵn sàng.');
        return false;
      }

      final completed = _finalResult!;
      var ready = false;
      void notifyListening() {
        if (ready || !canStart() || completed.isCompleted) return;
        ready = true;
        _readyTimer?.cancel();
        onListening();
      }

      _speech.errorListener = _errorListener = (SpeechRecognitionError error) {
        if (_disposed || request != _request || completed.isCompleted) return;
        _readyTimer?.cancel();
        completed.complete();
        onTranscript(_words, true);
        onError(switch (error.errorMsg) {
          'error_no_match' || 'error_speech_timeout' =>
            'Chưa nhận ra lời nói. Đợi micro sẵn sàng rồi nói lại nhé.',
          'error_network' || 'error_network_timeout' || 'error_server' =>
            'Dịch vụ nhận dạng chưa kết nối được. Kiểm tra mạng rồi thử lại.',
          'error_language_not_supported' || 'error_language_unavailable' =>
            'Thiết bị chưa sẵn sàng nhận dạng tiếng Việt.',
          'error_permission' => 'Hãy cấp quyền micro trong cài đặt thiết bị.',
          'error_audio_error' => 'Thiết bị chưa thu được âm thanh từ micro.',
          _ => 'Dịch vụ nhận dạng vừa ngừng. Bạn thử lại nhé.',
        });
      };
      await _speech.listen(
        listenOptions: SpeechListenOptions(
          localeId: 'vi_VN',
          listenMode: ListenMode.dictation,
          listenFor: const Duration(seconds: 25),
          pauseFor: const Duration(seconds: 5),
          partialResults: true,
        ),
        onSoundLevelChange: (level) {
          notifyListening();
          if (canStart() && !completed.isCompleted) onSoundLevel?.call(level);
        },
        onResult: (result) {
          if (_disposed || request != _request) return;
          notifyListening();
          final words = result.recognizedWords.trim();
          if (words.isNotEmpty) {
            _words = result.finalResult ? _correctNoon(words) : words;
          }
          if (result.finalResult && _finalResult?.isCompleted == false) {
            _shouldSend = _released && words.isNotEmpty;
            _finalResult!.complete();
          }
          onTranscript(_words, result.finalResult);
        },
      );
      if (canStart() && !ready && !completed.isCompleted) {
        _readyTimer = Timer(const Duration(milliseconds: 450), () {
          if (_speech.isListening) notifyListening();
        });
      }
      return !_disposed && request == _request;
    } catch (_) {
      if (!_disposed && request == _request) {
        onError('Không thể mở micro. Bạn thử lại nhé.');
      }
      return false;
    }
  }

  Future<ChatVoiceResult?> finish() async {
    final starting = _starting;
    if (starting == null || _released) return null;
    final request = _request;
    _released = true;
    try {
      if (!await starting || _disposed || request != _request) return null;
      if (_finalResult?.isCompleted == false) {
        await Future<void>.delayed(const Duration(milliseconds: 180));
        if (_disposed || request != _request) return null;
      }
      await _speech.stop();
      await _finalResult?.future.timeout(
        const Duration(milliseconds: 2300),
        onTimeout: () {},
      );
      return !_disposed && request == _request && _words.isNotEmpty
          ? (text: _words, shouldSend: _shouldSend)
          : null;
    } catch (_) {
      if (!_disposed && request == _request) {
        onError('Không thể lưu lời nói. Bạn thử lại nhé.');
      }
      return null;
    } finally {
      if (request == _request) {
        _clearCallbacks();
        _starting = null;
      }
    }
  }

  Future<void> cancel() async {
    _released = true;
    _request++;
    _clearCallbacks();
    if (_finalResult?.isCompleted == false) _finalResult!.complete();
    final starting = _starting;
    try {
      await starting;
      if (starting != null) await _speech.cancel();
    } catch (_) {
      // The platform may already have ended the session.
    } finally {
      if (identical(_starting, starting)) _starting = null;
    }
  }

  void _clearCallbacks() {
    _readyTimer?.cancel();
    _readyTimer = null;
    if (identical(_speech.errorListener, _errorListener)) {
      _speech.errorListener = null;
    }
    _errorListener = null;
  }

  void dispose() {
    _disposed = true;
    unawaited(cancel());
  }
}
