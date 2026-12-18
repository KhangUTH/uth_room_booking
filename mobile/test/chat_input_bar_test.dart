import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_input_bar.dart';

void main() {
  testWidgets('giữ hàng nhập 48 px khi mở và đóng trích dẫn', (tester) async {
    final input = TextEditingController();
    addTearDown(input.dispose);
    var quoting = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              child: StatefulBuilder(
                builder: (context, setState) => ChatInputBar(
                  input: input,
                  replyPreview: quoting ? 'Nội dung câu trả lời trước' : null,
                  onClearReply: () => setState(() => quoting = false),
                  image: null,
                  onPickPhoto: () {},
                  onRemovePhoto: () {},
                  onSend: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Finder button(String tooltip) => find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == tooltip,
    );
    expect(tester.getSize(find.byType(TextField)).height, 48);
    expect(tester.getSize(button('Gửi câu hỏi')), const Size.square(48));
    expect(
      tester.getSize(button('Bỏ câu đang trả lời')),
      const Size.square(44),
    );
    expect(find.text('Hỏi tiếp về câu này…'), findsOneWidget);
    await tester.tap(button('Bỏ câu đang trả lời'));
    await tester.pumpAndSettle();
    expect(find.text('Trả lời UTH AI'), findsNothing);
    expect(find.text('Hỏi UTH AI…'), findsOneWidget);
    expect(tester.getSize(find.byType(TextField)).height, 48);
  });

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
