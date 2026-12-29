import 'package:flutter/material.dart';

class BookingStatusBadge extends StatelessWidget {
  const BookingStatusBadge.maintenance({super.key})
    : label = 'Bảo trì',
      color = const Color(0xFFB54708),
      background = const Color(0xFFFFEAD5);

  const BookingStatusBadge(
    this.label, {
    super.key,
    required this.color,
    required this.background,
  });

  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(color: color, fontSize: 10),
      ),
    ),
  );
}
