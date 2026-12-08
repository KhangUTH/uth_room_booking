import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_input_bar.dart';

void main() {
  testWidgets('xem và gỡ ảnh trong ô chat ở chiều rộng 320', (tester) async {
    final photo = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aGZkAAAAASUVORK5CYII=',
    );
    final input = TextEditingController();
    addTearDown(input.dispose);
    var attached = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            child: SizedBox(
              width: 320,
              child: StatefulBuilder(
                builder: (context, setState) => ChatInputBar(
                  input: input,
                  image: attached ? photo : null,
                  onRemovePhoto: () => setState(() => attached = false),
                  onSend: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Ảnh đính kèm'), findsOneWidget);
    expect(tester.getSize(find.byType(Image)), const Size.square(52));
    final send = find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == 'Gửi câu hỏi',
    );
    expect(tester.widget<IconButton>(send).onPressed, isNotNull);
    await tester.tap(find.byTooltip('Gỡ ảnh đính kèm'));
    await tester.pump();
    expect(find.text('Ảnh đính kèm'), findsNothing);
    expect(tester.widget<IconButton>(send).onPressed, isNull);
    expect(tester.takeException(), isNull);
  });
}
