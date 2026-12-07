import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uth_room_booking/features/auth/data/auth_store.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/booking/data/booking_store.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';

const _url = String.fromEnvironment('TEST_SUPABASE_URL');
const _key = String.fromEnvironment('TEST_SUPABASE_PUBLISHABLE_KEY');
const _student = String.fromEnvironment('TEST_STUDENT_LOGIN');
const _studentPassword = String.fromEnvironment('TEST_STUDENT_PASSWORD');
const _observer = String.fromEnvironment('TEST_TEACHER_LOGIN');
const _observerPassword = String.fromEnvironment('TEST_TEACHER_PASSWORD');
const _bookingId = String.fromEnvironment('TEST_CANCEL_BOOKING_ID');
const _allowWrites = bool.fromEnvironment('TEST_ALLOW_WRITES');
const _timeout = Duration(seconds: 10);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Supabase: hủy đơn chỉ báo chủ đơn và đúng ngày, đúng loại tài nguyên',
    (_) async {
      expect(
        Uri.parse(_url).host,
        isNot('oveodjqeffgrfynfudog.supabase.co'),
        reason: 'Ca hủy đơn chỉ ghi vào Supabase thử nghiệm.',
      );

      final owner = SupabaseClient(_url, _key);
      final observer = SupabaseClient(_url, _key);
      addTearDown(owner.dispose);
      addTearDown(observer.dispose);
      await authenticateWithSupabase(
        owner,
        null,
        _student,
        _studentPassword,
        UserRole.student,
        false,
      );
      await authenticateWithSupabase(
        observer,
        null,
        _observer,
        _observerPassword,
        UserRole.teacher,
        false,
      );

      final ownerStore = BookingStore(owner);
      final observerStore = BookingStore(observer);
      final fixture = (await ownerStore.history())
          .where((row) => row.id == _bookingId)
          .firstOrNull;
      expect(
        fixture,
        isNotNull,
        reason: 'Đơn hủy phải thuộc sinh viên thử nghiệm.',
      );
      final booking = fixture!.booking;
      expect(
        booking.status,
        BookingStatus.pending,
        reason: 'Chuẩn bị đơn Chờ duyệt mới.',
      );
      final slot = booking.slot;
      final day = slot.date;
      final nextDay = DateTime(day.year, day.month, day.day + 1);
      final isRoom = booking.asset.capacity > 0;
      expect(
        await observerStore.busySlots(day),
        contains(slot),
        reason: 'Ca phải đang được giữ trước khi hủy.',
      );

      final ownerTopic = ownerStore.ownBookingsTopic!;
      final personal = _Probe(owner, ownerTopic);
      final matching = _Probe(
        observer,
        BookingStore.slotsTopic(day, isRoom: isRoom),
      );
      final otherDay = _Probe(
        observer,
        BookingStore.slotsTopic(nextDay, isRoom: isRoom),
      );
      final otherKind = _Probe(
        observer,
        BookingStore.slotsTopic(day, isRoom: !isRoom),
      );
      final observerOwn = _Probe(observer, observerStore.ownBookingsTopic!);
      final privateTopicDenied = _Probe(observer, ownerTopic);
      await Future.wait([
        for (final probe in [
          personal,
          matching,
          otherDay,
          otherKind,
          observerOwn,
        ])
          probe.waitUntilJoined(),
        privateTopicDenied.expectDenied(),
      ]);

      await ownerStore.cancel(_bookingId).timeout(_timeout);
      await Future.wait([personal.waitForChange(), matching.waitForChange()]);
      expect(
        (await ownerStore.bookingById(_bookingId))?.status,
        BookingStatus.cancelled,
      );
      expect(
        await observerStore.busySlots(day),
        isNot(contains(slot)),
        reason: 'Có Broadcast nhưng API lịch vẫn báo ca bận.',
      );

      // Give the unrelated subscriptions a bounded window to surface leaks.
      await Future<void>.delayed(const Duration(seconds: 1));
      for (final probe in [
        otherDay,
        otherKind,
        observerOwn,
        privateTopicDenied,
      ]) {
        expect(
          probe.received,
          0,
          reason: 'Nhận sự kiện ở kênh không liên quan ${probe.topic}.',
        );
      }
    },
    skip:
        !_allowWrites ||
        [
          _url,
          _key,
          _student,
          _studentPassword,
          _observer,
          _observerPassword,
          _bookingId,
        ].any((value) => value.isEmpty),
  );
}

class _Probe {
  _Probe(SupabaseClient client, this.topic) {
    client
        .channel(topic, opts: const RealtimeChannelConfig(private: true))
        .onBroadcast(
          event: 'changed',
          callback: (_) {
            received++;
            if (!_firstChange.isCompleted) _firstChange.complete();
          },
        )
        .subscribe((status, _) {
          if (!_joined.isCompleted) _joined.complete(status);
        });
  }

  final String topic;
  final _joined = Completer<RealtimeSubscribeStatus>();
  final _firstChange = Completer<void>();
  int received = 0;

  Future<RealtimeSubscribeStatus> _joinStatus() => _joined.future.timeout(
    _timeout,
    onTimeout: () => fail('Realtime không phản hồi khi mở kênh $topic.'),
  );

  Future<void> waitUntilJoined() async => expect(
    await _joinStatus(),
    RealtimeSubscribeStatus.subscribed,
    reason: 'Không đăng ký được kênh $topic.',
  );

  Future<void> expectDenied() async => expect(
    await _joinStatus(),
    RealtimeSubscribeStatus.channelError,
    reason: 'Tài khoản khác phải bị từ chối khi đăng ký kênh $topic.',
  );

  Future<void> waitForChange() => _firstChange.future.timeout(
    _timeout,
    onTimeout: () =>
        fail('Không nhận Broadcast trên kênh $topic sau khi hủy đơn.'),
  );
}
