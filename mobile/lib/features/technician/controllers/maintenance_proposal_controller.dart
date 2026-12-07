import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../booking/data/sample_booking_data.dart';
import '../data/maintenance_proposal_store.dart';
import '../models/maintenance_proposal.dart';

class MaintenanceProposalController extends Cubit<List<MaintenanceProposal>> {
  MaintenanceProposalController({SupabaseClient? client})
    : _store = client == null ? null : MaintenanceProposalStore(client),
      super(
        client == null
            ? [
                MaintenanceProposal(
                  asset: sampleBookingRooms[1],
                  reason: 'Kiểm tra định kỳ máy trạm.',
                  status: MaintenanceStatus.approved,
                ),
                MaintenanceProposal(
                  asset: sampleBookingEquipment.first,
                  reason: 'Kiểm tra nguồn cấp ổ điện.',
                  status: MaintenanceStatus.rejected,
                ),
              ]
            : const [],
      );

  final MaintenanceProposalStore? _store;
  int _revision = 0;

  bool get isLive => _store != null;
  List<MaintenanceProposal> get proposals => state;

  Future<MaintenanceProposal?> proposalById(String id) async =>
      _store?.byId(id);

  Future<void> refresh() async {
    final store = _store;
    if (store == null) return;
    final revision = ++_revision;
    final rows = await store.list();
    if (isClosed || revision != _revision) return;
    emit(List.unmodifiable(rows));
  }

  Future<void> submit(MaintenanceProposal proposal) async {
    final store = _store;
    if (store == null) {
      emit(List.unmodifiable([proposal, ...state]));
      return;
    }
    final saved = await store.submit(proposal);
    if (isClosed) return;
    _revision++;
    emit(
      List.unmodifiable([saved, ...state.where((item) => item.id != saved.id)]),
    );
  }

  Future<void> cancel(MaintenanceProposal proposal) async {
    if (proposal.status != MaintenanceStatus.pending) return;
    final store = _store;
    final id = proposal.id;
    if (store != null && id != null) {
      final cancelled = await store.cancel(id);
      if (isClosed) return;
      _revision++;
      emit(
        List.unmodifiable([
          for (final item in state) item.id == id ? cancelled : item,
        ]),
      );
      return;
    }
    final index = state.indexOf(proposal);
    if (index == -1) return;
    final cancelled = MaintenanceProposal(
      asset: proposal.asset,
      reason: proposal.reason,
      status: MaintenanceStatus.cancelled,
    );
    emit(List.unmodifiable([...state]..[index] = cancelled));
  }
}
