import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uth_room_booking/features/ai_chat/widgets/chat_room_suggestions.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';

void main() {
  final day = DateTime(2030, 3, 12);
  final assets = List.generate(7, (index) {
    final name = 'Phòng máy H50$index';
    final BookingAsset asset = (
      id: 'room-$index',
      name: name,
      detail: 'Toà H, Tầng 5 · 32 máy',
      capacity: 32,
      slots: const [],
    );
    return (asset: asset, slot: (date: day, asset: asset.bookingKey, index: 2));
  });

  testWidgets('hiện tối đa năm phòng, mở thêm và giữ đúng ca', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    BookingSlot? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 800),
              disableAnimations: true,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(44, 0, 12, 0),
              child: ChatRoomSuggestions(
                assets: assets,
                animate: true,
                onOpen: (slot, _) => opened = slot,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('07 PHÒNG'), findsOneWidget);
    expect(find.text('H500'), findsOneWidget);
    expect(find.text('H505'), findsNothing);
    expect(find.text('Mở ca trong Lịch'), findsNWidgets(5));
    expect(tester.takeException(), isNull);
    final more = find.text('Xem thêm');
    await tester.ensureVisible(more);
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.text('Mở ca trong Lịch'), findsNWidgets(7));
    final open = find.text('Mở ca trong Lịch').last;
    await tester.ensureVisible(open);
    await tester.tap(open);
    expect(opened, assets.last.slot);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tiêu đề và từng thẻ xuất hiện đúng thứ tự', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatRoomSuggestions(
            assets: assets.take(3).toList(),
            animate: true,
            onOpen: (_, _) {},
          ),
        ),
      ),
    );
    double opacity(String label) => tester
        .widget<Opacity>(
          find
              .ancestor(of: find.text(label), matching: find.byType(Opacity))
              .first,
        )
        .opacity;
    await tester.pump(const Duration(milliseconds: 250));
    expect(opacity('PHÒNG MÁY ĐỀ XUẤT'), 0);
    await tester.pump(const Duration(milliseconds: 250));
    expect(opacity('PHÒNG MÁY ĐỀ XUẤT'), greaterThan(0));
    expect(opacity('H500'), greaterThan(0));
    expect(opacity('H501'), 0);
    await tester.pumpAndSettle();
    expect(opacity('H502'), 1);
  });

  testWidgets('gộp ca thiết bị, giữ tên, vị trí và đúng ca khi mở Lịch', (
    tester,
  ) async {
    const BookingAsset device = (
      id: 'mic',
      name: 'Micro TOA DM-1100',
      detail: 'H005 - Trung Tâm Thông Tin Thư Viện',
      capacity: 0,
      slots: [],
    );
    final slots = [
      for (final index in [1, 3])
        (date: day, asset: device.bookingKey, index: index),
    ];
    BookingSlot? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 264,
            child: ChatRoomSuggestions(
              assets: [for (final slot in slots) (asset: device, slot: slot)],
              animate: false,
              onOpen: (slot, _) => opened = slot,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('01 THIẾT BỊ'), findsOneWidget);
    expect(find.text(device.name), findsOneWidget);
    expect(find.text(device.detail), findsOneWidget);
    expect(find.text('0 máy'), findsNothing);
    expect(find.text('Mở ca trong Lịch'), findsNWidgets(2));
    await tester.tap(find.text('Mở ca trong Lịch').last);
    expect(opened, slots.last);
    expect(tester.takeException(), isNull);
  });

  testWidgets('một phòng có nhiều ca giữ từng nút mở đúng ca', (tester) async {
    final first = assets.first;
    final secondSlot = (date: day, asset: first.asset.bookingKey, index: 3);
    BookingSlot? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatRoomSuggestions(
            assets: [first, (asset: first.asset, slot: secondSlot)],
            animate: false,
            onOpen: (slot, _) => opened = slot,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('01 PHÒNG'), findsOneWidget);
    expect(find.text('H500'), findsOneWidget);
    expect(find.text('Mở ca trong Lịch'), findsNWidgets(2));
    await tester.tap(find.text('Mở ca trong Lịch').last);
    expect(opened, secondSlot);
  });
}
