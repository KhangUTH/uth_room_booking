import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_input_bar.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_voice_sheet.dart';

void main() {
  testWidgets('gửi kết quả cuối khi thả và giữ lời bị cắt trong ô nhập', (
    tester,
  ) async {
    const channel = MethodChannel('plugin.csdcorp.com/speech_to_text');
    final calls = <String>[];
    var permitted = false;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return switch (call.method) {
        'has_permission' => permitted,
        'initialize' || 'listen' => true,
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final input = TextEditingController();
    addTearDown(input.dispose);
    final sent = <String>[];
    Future<void> platformEvent(String method, Object arguments) async {
      await messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall(method, arguments),
        ),
        (_) {},
      );
      await tester.pump();
    }

    Future<void> recognize(String words, {required bool isFinal}) async {
      await messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall(
            'textRecognition',
            jsonEncode({
              'resultType': isFinal ? 2 : 0,
              'alternates': [
                {'recognizedWords': words, 'confidence': .9},
              ],
            }),
          ),
        ),
        (_) {},
      );
      await tester.pump();
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: ChatInputBar(
            input: input,
            image: null,
            onPickPhoto: () {},
            onRemovePhoto: () {},
            onSend: sent.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Nhập bằng giọng nói'));
    await tester.pumpAndSettle();
    expect(find.text('Giữ để nói'), findsOneWidget);
    expect(
      tester.getSize(find.byType(ChatVoiceSheet)).width,
      tester.view.physicalSize.width / tester.view.devicePixelRatio,
    );
    final screenHeight =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    expect(
      tester.getSize(find.byType(ChatVoiceSheet)).height,
      lessThan(screenHeight / 2),
    );
    expect(tester.getBottomLeft(find.byType(ChatVoiceSheet)).dy, screenHeight);
    expect(find.byTooltip('Đóng bảng micro'), findsOneWidget);
    expect(calls, isEmpty);

    final deniedGesture = await tester.startGesture(
      tester.getCenter(find.byIcon(Icons.mic_rounded)),
    );
    await tester.pump();
    expect(calls, ['has_permission']);
    expect(
      find.text('Hãy cấp quyền micro và nhận dạng giọng nói trong Cài đặt.'),
      findsOneWidget,
    );
    await deniedGesture.up();
    await tester.pump();
    permitted = true;

    final gesture = await tester.startGesture(
      tester.getCenter(find.byIcon(Icons.mic_rounded)),
    );
    await tester.pump();
    expect(calls, contains('listen'));
    expect(calls, isNot(contains('locales')));
    expect(find.text('Đang mở micro…'), findsOneWidget);
    await platformEvent('notifyStatus', 'listening');
    await platformEvent('soundLevelChange', 1.0);
    expect(find.text('Đang nghe · Thả để gửi'), findsOneWidget);
    final waves = find.ancestor(
      of: find.byIcon(Icons.mic_rounded),
      matching: find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter != null,
      ),
    );
    expect(waves, findsOneWidget);
    await recognize('Mai mình có', isFinal: false);
    expect(find.text('Mai mình có'), findsOneWidget);
    expect(sent, isEmpty);

    await gesture.up();
    await tester.pump();
    expect(waves, findsNothing);
    expect(calls, isNot(contains('stop')));
    await tester.pump(const Duration(milliseconds: 180));
    expect(calls, contains('stop'));
    expect(sent, isEmpty);
    await recognize('Ngày mai ca chưa còn phòng không?', isFinal: true);
    await tester.pumpAndSettle();
    final expectedSent = ['Ngày mai ca trưa còn phòng không?'];
    expect(sent, expectedSent);
    expect(find.text('Giữ để nói'), findsNothing);

    for (final (recognized, expected) in [
      ('Ca chưa thì sao?', 'Ca trưa thì sao?'),
      ('Mình muốn xem buổi chưa', 'Mình muốn xem buổi trưa'),
      ('Mình đã đặt ca chưa?', 'Mình đã đặt ca chưa?'),
      (
        'Ca chưa duyệt có trong lịch không?',
        'Ca chưa duyệt có trong lịch không?',
      ),
    ]) {
      await tester.tap(find.byTooltip('Nhập bằng giọng nói'));
      await tester.pumpAndSettle();
      final hold = await tester.startGesture(
        tester.getCenter(find.byIcon(Icons.mic_rounded)),
      );
      await tester.pump();
      await hold.up();
      await tester.pump(const Duration(milliseconds: 180));
      await recognize(recognized, isFinal: true);
      await tester.pumpAndSettle();
      expectedSent.add(expected);
      expect(sent, expectedSent);
    }

    for (final earlyFinal in [true, false]) {
      input.text = 'Ngày mai';
      await tester.tap(find.byTooltip('Nhập bằng giọng nói'));
      await tester.pumpAndSettle();
      final hold = await tester.startGesture(
        tester.getCenter(find.byIcon(Icons.mic_rounded)),
      );
      await tester.pump();
      await recognize('mình muốn', isFinal: earlyFinal);
      if (earlyFinal) {
        expect(find.text('Đã ngừng nghe · Thả để xem lại'), findsOneWidget);
      }
      await hold.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      await tester.pump(const Duration(milliseconds: 2300));
      await tester.pumpAndSettle();
      expect(sent, expectedSent);
      expect(input.text, 'Ngày mai mình muốn');
    }

    await tester.tap(find.byTooltip('Nhập bằng giọng nói'));
    await tester.pumpAndSettle();
    final failed = await tester.startGesture(
      tester.getCenter(find.byIcon(Icons.mic_rounded)),
    );
    await tester.pump();
    await platformEvent(
      'notifyError',
      jsonEncode({'errorMsg': 'error_network', 'permanent': false}),
    );
    expect(find.text('Đã ngừng nghe · Thả để thử lại'), findsOneWidget);
    await failed.up();
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Dịch vụ nhận dạng chưa kết nối được. Kiểm tra mạng rồi thử lại.',
      ),
      findsOneWidget,
    );
    expect(sent, expectedSent);
  });
}
