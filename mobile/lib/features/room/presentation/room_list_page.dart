import 'package:flutter/material.dart';

import '../../../theme/app_colors.dart';

import '../data/sample_rooms.dart';

class RoomListPage extends StatelessWidget {
  const RoomListPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.appBar,
        foregroundColor: Colors.white,
        flexibleSpace: const DecoratedBox(
          decoration: BoxDecoration(gradient: AppColors.appBarGradient),
        ),
        title: const Text('Danh sách phòng'),
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: sampleRooms.length,
        separatorBuilder: (context, index) => const SizedBox(height: 8),
        itemBuilder: (_, i) {
          final r = sampleRooms[i];
          return Card(
            child: ListTile(
              leading: const Icon(Icons.meeting_room),
              title: Text(r.name),
              subtitle: Text(r.status),
            ),
          );
        },
      ),
    );
  }
}
