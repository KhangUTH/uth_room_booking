import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uth_room_booking/features/ai_chat/data/booking_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/gemini_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/lab_activity_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/data/lab_help_chat_repository.dart';
import 'package:uth_room_booking/features/ai_chat/models/chat_message.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/notifications/data/notice_store.dart';
import 'package:uth_room_booking/features/technician/controllers/maintenance_proposal_controller.dart';

void main() {
  test(
    'reads inbox filters and follow-ups locally for all three roles',
    () async {
      final remote = <Map<String, dynamic>>[];
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/app_notifications')) {
            expect(request.method, 'GET');
            return _json(request, [
              {
                'id': 2,
                'title': 'Đăng ký đã duyệt',
                'message': 'Phòng H509 đã được duyệt.',
                'created_at': '2026-12-01T04:00:00Z',
                'is_read': false,
              },
              {
                'id': 1,
                'title': 'Sự cố đã hoàn tất',
                'message': 'Kỹ thuật viên đã xử lý xong.',
                'created_at': '2026-12-01T03:00:00Z',
                'is_read': true,
              },
            ]);
          }
          expect(request.url.path, endsWith('/classify-uth-chat'));
          remote.add(jsonDecode(request.body) as Map<String, dynamic>);
          return _json(request, {'intent': 'public_insufficient'});
        }),
      );
      addTearDown(client.dispose);
      final store = NoticeStore(client);
      addTearDown(store.close);
      for (final role in UserRole.values) {
        final repo = _repository(client, role, notices: store);
        final unread = await repo.replyTo(
          ChatMessage(
            'Mình có thông báo UTH Lab nào chưa đọc?',
            previousSchedule: const ChatReply(
              ChatReplyType.schedule,
              'Bạn chưa có đăng ký nào.',
            ),
          ),
        );
        expect(unread.topic, ChatTopic.labUnreadNotices);
        expect(unread.text, contains('Đăng ký đã duyệt'));
        expect(unread.text, isNot(contains('Sự cố đã hoàn tất')));
        final read = await repo.replyTo(
          ChatMessage('con cai da doc?', previousTopic: unread.topic),
        );
        expect(read.text, contains('Sự cố đã hoàn tất'));
        expect(read.text, isNot(contains('Đăng ký đã duyệt')));
        final latest = await repo.replyTo(
          ChatMessage('Cái mới nhất thì sao?', previousTopic: read.topic),
        );
        expect(latest.text, contains('Kỹ thuật viên đã xử lý xong.'));
        final all = await repo.replyTo(
          ChatMessage('Còn tất cả thì sao?', previousTopic: latest.topic),
        );
        expect(all.topic, ChatTopic.labNotices);
        expect(all.text, contains('Đăng ký đã duyệt'));
        expect(all.text, contains('Sự cố đã hoàn tất'));
        final help = await repo.replyTo(ChatMessage('Làm sao bật thông báo?'));
        expect(help.text, contains('Cá nhân'));
      }
      expect(store.read, {1});
      expect(remote, isEmpty);
      await _repository(client, UserRole.student, notices: store).replyTo(
        ChatMessage(
          'Thông báo tuyển sinh UTH có gì?',
          previousTopic: ChatTopic.labNotices,
        ),
      );
      expect(remote.single['message'], 'Thông báo tuyển sinh UTH có gì?');
      expect(remote.single.containsKey('previousTopic'), isFalse);
      await _repository(client, UserRole.student, notices: store).replyTo(
        ChatMessage(
          'UTH có thông báo nghỉ Tết chưa?',
          previousTopic: ChatTopic.labNotices,
        ),
      );
      expect(remote.last['message'], 'UTH có thông báo nghỉ Tết chưa?');
      expect(remote.length, 2);
    },
  );

  test(
    'reads the actual decision, then filters a follow-up by asset and role',
    () async {
      var loads = 0;
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        httpClient: MockClient((request) async {
          expect(request.url.path, endsWith('/maintenance_proposals'));
          expect(request.method, 'GET');
          loads++;
          return _json(request, [
            {
              'id': '2',
              'room_id': 'room-509',
              'reason': 'Thay thiết bị',
              'status': 'pending',
              'rooms': {'name': 'Phòng máy H509', 'capacity': 32},
            },
            {
              'id': '1',
              'room_id': 'room-507',
              'reason': 'Thay thiết bị',
              'status': 'approved',
              'rooms': {'name': 'Phòng máy H507', 'capacity': 32},
            },
          ]);
        }),
      );
      addTearDown(client.dispose);
      final maintenance = MaintenanceProposalController(client: client);
      final tech = _repository(
        client,
        UserRole.technician,
        maintenance: maintenance,
      );
      final question = ChatMessage(
        'Đề xuất bảo trì của tôi đã được duyệt chưa?',
      );
      final decision = await tech.replyTo(question);
      final create = await tech.replyTo(ChatMessage('Đề xuất thiết bị ở đâu?'));
      expect(create.topic, ChatTopic.equipmentProposal);
      expect(decision.text, contains('H509 · Chờ duyệt'));
      expect(decision.text, isNot(contains('H507')));
      final next = await tech.replyTo(
        ChatMessage('con phong H507?', previousTopic: decision.topic),
      );
      expect(next.text, contains('H507 · Đã duyệt'));
      final approved = await tech.replyTo(
        ChatMessage('còn cái đã duyệt?', previousTopic: next.topic),
      );
      expect(approved.text, contains('H507 · Đã duyệt'));
      expect(approved.text, isNot(contains('H509')));
      for (final role in [UserRole.student, UserRole.teacher]) {
        await _repository(
          client,
          role,
          maintenance: maintenance,
        ).replyTo(question);
      }
      expect(loads, 3);
    },
  );
}

LabActivityChatRepository _repository(
  SupabaseClient client,
  UserRole role, {
  NoticeStore? notices,
  MaintenanceProposalController? maintenance,
}) => LabActivityChatRepository(
  GeminiChatRepository(
    client,
    LabHelpChatRepository(
      BookingChatRepository(loadSchedule: (_) async => []),
      role,
    ),
  ),
  role,
  notices: notices,
  maintenance: maintenance,
);

http.Response _json(http.Request request, Object data) => http.Response(
  jsonEncode(data),
  200,
  request: request,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
