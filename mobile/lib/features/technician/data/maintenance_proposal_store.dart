import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uth_room_booking/core/network/submission_id.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/features/technician/models/maintenance_proposal.dart';

class MaintenanceProposalStore {
  MaintenanceProposalStore(this._client);

  final SupabaseClient _client;
  // Keep the same key if a response is lost and the form is reopened.
  final _requests = <(String?, String, String, String), String>{};
  static const _fields =
      'id,room_id,equipment_id,reason,status,'
      'rooms(name,location,capacity),equipment(name,location)';
  static const _timeout = Duration(seconds: 12);

  Future<MaintenanceProposal?> byId(String id) async {
    final row = await _client
        .from('maintenance_proposals')
        .select(_fields)
        .eq('id', id)
        .maybeSingle()
        .timeout(_timeout);
    return row == null ? null : _decode(row);
  }

  Future<List<MaintenanceProposal>> list() async {
    final rows = await _client
        .from('maintenance_proposals')
        .select(_fields)
        .order('created_at', ascending: false)
        .order('id')
        .timeout(_timeout);
    return rows.map(_decode).toList();
  }

  Future<MaintenanceProposal> submit(MaintenanceProposal proposal) async {
    final isRoom = proposal.asset.capacity > 0;
    final assetId = proposal.asset.id;
    if (assetId == null) {
      throw StateError('Danh mục chưa có mã tài sản.');
    }
    final field = isRoom ? 'room_id' : 'equipment_id';
    final owner = _client.auth.currentUser?.id;
    final key = (owner, field, assetId, proposal.reason);
    final requestId = _requests.putIfAbsent(key, generateSubmissionId);
    Map<String, dynamic> row;
    try {
      row = await _client
          .from('maintenance_proposals')
          .insert({
            'request_id': requestId,
            field: assetId,
            'reason': proposal.reason,
          }, defaultToNull: false)
          .select(_fields)
          .single()
          .timeout(_timeout);
    } catch (error) {
      if (error is PostgrestException && error.code != '23505') rethrow;
      if (_client.auth.currentUser?.id != owner) rethrow;
      final existing = await _client
          .from('maintenance_proposals')
          .select(_fields)
          .eq('request_id', requestId)
          .eq(field, assetId)
          .maybeSingle()
          .timeout(_timeout);
      if (existing == null || existing['reason'] != proposal.reason) rethrow;
      row = existing;
    }
    final saved = _decode(row);
    _requests.remove(key);
    return saved;
  }

  Future<MaintenanceProposal> cancel(String id) async {
    final row = await _client
        .from('maintenance_proposals')
        .update({'status': 'cancelled'})
        .eq('id', id)
        .eq('status', 'pending')
        .select(_fields)
        .single()
        .timeout(_timeout);
    return _decode(row);
  }

  MaintenanceProposal _decode(Map<String, dynamic> row) {
    final room = row['rooms'] as Map<String, dynamic>?;
    final asset = room ?? row['equipment'] as Map<String, dynamic>;
    final name = asset['name'] as String;
    return MaintenanceProposal(
      id: row['id'] as String,
      asset: (
        id: (row['room_id'] ?? row['equipment_id']) as String?,
        name: name,
        detail: asset['location'] as String? ?? '',
        capacity: room?['capacity'] as int? ?? 0,
        slots: const <SlotStatus>[],
      ),
      reason: row['reason'] as String,
      status: MaintenanceStatus.values.byName(row['status'] as String),
    );
  }
}
