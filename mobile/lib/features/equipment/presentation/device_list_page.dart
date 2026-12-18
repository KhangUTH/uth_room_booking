import 'package:flutter/material.dart';

import '../../../theme/app_colors.dart';

import '../data/sample_devices.dart';

class DeviceListPage extends StatelessWidget {
  const DeviceListPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.appBar,
        foregroundColor: Colors.white,
        flexibleSpace: const DecoratedBox(
          decoration: BoxDecoration(gradient: AppColors.appBarGradient),
        ),
        title: const Text('Danh sách thiết bị'),
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: sampleDevices.length,
        separatorBuilder: (context, index) => const SizedBox(height: 8),
        itemBuilder: (_, i) {
          final d = sampleDevices[i];
          return Card(
            child: ListTile(
              leading: const Icon(Icons.devices_other),
              title: Text(d.name),
              subtitle: Text(d.status),
            ),
          );
        },
      ),
    );
  }
}
