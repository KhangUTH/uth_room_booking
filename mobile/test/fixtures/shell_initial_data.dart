import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/booking/data/asset_catalog.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/features/technician/models/maintenance_proposal.dart';
import 'package:uth_room_booking/shared/layouts/main_shell.dart';

import 'demo_group_booking_cubit.dart';
import 'mock_chat_repository.dart';
import 'sample_booking_data.dart';
import 'sample_notices.dart';
import 'sample_rooms.dart';
import 'sample_technician_tasks.dart';

const testCatalog = (
  rooms: sampleBookingRooms,
  equipment: sampleBookingEquipment,
  roomsUnavailableToTeachers: {sampleLibraryRoomName},
);
final AssetCatalog testReportCatalog = (
  rooms: [
    for (final room in sampleRooms)
      (
        name: room.name,
        id: null,
        detail: '',
        capacity: 1,
        slots: [
          room.status == 'Bảo trì' ? SlotStatus.maintenance : SlotStatus.free,
        ],
      ),
  ],
  equipment: sampleBookingEquipment,
  roomsUnavailableToTeachers: const {},
);
ShellInitialData testInitialData(UserRole role) => ShellInitialData(
  catalog: testCatalog,
  reportCatalog: testReportCatalog,
  courses: sampleTeachingCourses,
  bookings: createSampleBookings,
  notices: role == UserRole.technician
      ? technicianNotices.reversed.toList()
      : demoNotices,
  jobs: createSampleTechnicianTasks,
  proposals: [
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
  ],
  availableRooms: 3,
  createLocalGroupSession: DemoGroupBookingCubit.new,
  localChat: (local) => MockChatRepository(
    loadSchedule: local.loadSchedule,
    loadScheduleForDate: local.loadScheduleForDate,
    loadHistory: local.loadHistory,
    loadBookingForSlot: local.loadBookingForSlot,
  ),
);
