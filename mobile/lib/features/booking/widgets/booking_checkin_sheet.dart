import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:uth_room_booking/features/booking/controllers/booking_controller.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';

Future<void> showLocalCheckinSheet(
  BuildContext context, {
  required String token,
  required String shortCode,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) =>
      _CheckinContent(token: token, shortCode: shortCode, demo: true),
);

Future<void> showBookingCheckinSheet(
  BuildContext context, {
  required BookingController bookings,
  required String bookingId,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => BlocBuilder<BookingController, BookingState>(
    bloc: bookings,
    builder: (_, _) {
      final group = bookings.groupById(bookingId);
      final approved = group?.booking.status == BookingStatus.approved;
      return _CheckinContent(
        token: approved ? group?.details.checkinToken : null,
        shortCode: approved ? group?.details.checkinShortCode : null,
      );
    },
  ),
);

class _CheckinContent extends StatelessWidget {
  const _CheckinContent({
    required this.token,
    required this.shortCode,
    this.demo = false,
  });

  final String? token;
  final String? shortCode;
  final bool demo;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (demo) const Text('Dữ liệu demo', textAlign: TextAlign.center),
          const Text(
            'MÃ CHECK-IN PHÒNG',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          if (token != null && shortCode != null) ...[
            Center(
              child: QrImageView(
                data: 'uthlab://checkin?t=$token',
                backgroundColor: Colors.white,
                size: 200,
              ),
            ),
            Text(
              shortCode!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 24,
                letterSpacing: 3,
                fontWeight: FontWeight.bold,
              ),
            ),
          ] else
            const Text(
              'Mã check-in không còn hiệu lực.',
              textAlign: TextAlign.center,
            ),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Đóng'),
          ),
        ],
      ),
    ),
  );
}
