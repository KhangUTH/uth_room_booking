import 'package:flutter/material.dart';
import 'package:uth_room_booking/features/booking/data/asset_catalog.dart';
import 'package:uth_room_booking/features/booking/models/booking.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

class AssetCatalogList extends StatefulWidget {
  const AssetCatalogList({super.key, this.catalog, required this.rooms});
  final bool rooms;
  final Future<AssetCatalog> Function()? catalog;

  @override
  State<AssetCatalogList> createState() => _AssetCatalogListState();
}

class _AssetCatalogListState extends State<AssetCatalogList> {
  Future<AssetCatalog>? _catalog;

  @override
  void initState() {
    super.initState();
    _catalog = widget.catalog?.call();
  }

  @override
  Widget build(BuildContext context) {
    final rooms = widget.rooms;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.appBar,
        foregroundColor: Colors.white,
        flexibleSpace: const DecoratedBox(
          decoration: BoxDecoration(gradient: AppColors.appBarGradient),
        ),
        title: rooms
            ? const Text('Danh sách phòng')
            : const Text('Danh sách thiết bị'),
      ),
      body: FutureBuilder<AssetCatalog>(
        future: _catalog,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return const Center(child: Text('Không tải được danh mục.'));
          }
          final assets =
              (rooms ? snapshot.data?.rooms : snapshot.data?.equipment) ??
              const <BookingAsset>[];
          if (assets.isEmpty) {
            return Center(
              child: Text(rooms ? 'Chưa có phòng.' : 'Chưa có thiết bị.'),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: assets.length,
            separatorBuilder: (context, index) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final asset = assets[i];
              return Card(
                child: ListTile(
                  leading: rooms
                      ? const Icon(Icons.meeting_room)
                      : const Icon(Icons.devices_other),
                  title: Text(asset.name),
                  subtitle: Text(asset.detail),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
