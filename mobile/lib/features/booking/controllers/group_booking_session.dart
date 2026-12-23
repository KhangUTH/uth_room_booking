import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';

/// Optional local group session supplied by a caller without a BookingStore.
abstract class GroupBookingSession extends Cubit<List<GroupInvitation>> {
  GroupBookingSession() : super(const []);
  ({String token, String shortCode}) get checkinCode;
  int? parentOf(int index);
  List<int> equipmentFor(int roomIndex);
  void linkLatestEquipment(GroupInvitation group);
  GroupInvitation? groupAt(BookingSlot slot);
  bool holdsShift(DateTime date, int index);
  GroupInvitation? start(BookingSlot slot, BookingAsset asset, int count);
  bool simulateMember(BookingSlot slot);
  void cancel(BookingSlot slot);
}
