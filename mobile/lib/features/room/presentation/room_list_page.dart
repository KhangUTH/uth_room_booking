import 'package:uth_room_booking/features/booking/widgets/asset_catalog_list.dart';

class RoomListPage extends AssetCatalogList {
  const RoomListPage({super.key, super.catalog, super.controller})
    : super(rooms: true);
}
