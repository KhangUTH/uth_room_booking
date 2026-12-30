import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/core/realtime/foreground_realtime_refresh.dart';
import 'package:uth_room_booking/features/booking/data/asset_catalog.dart';
import 'package:uth_room_booking/features/booking/data/booking_store.dart';

typedef CatalogState = ({AssetCatalog? catalog, bool loading, bool failed});

class ShellCatalogController extends Cubit<CatalogState> {
  ShellCatalogController({this.load, AssetCatalog? initialCatalog})
    : super((catalog: initialCatalog, loading: load != null, failed: false)) {
    reload();
  }

  final Future<AssetCatalog> Function()? load;
  Future<AssetCatalog?>? _reloading;
  ForegroundRealtimeRefresh? _rooms;
  bool _invalidated = false;

  void watchRooms(BookingStore store) {
    if (load == null || isClosed) return;
    _rooms ??= store.watchChanges(
      BookingStore.roomStatusTopic,
      invalidate,
      isVisible: () => !isClosed,
    );
  }

  Future<void> invalidate() async {
    _invalidated = true;
    await reload();
  }

  @override
  Future<void> close() {
    _rooms?.dispose();
    return super.close();
  }

  Future<AssetCatalog?> reload() =>
      _reloading ??= _reloadOnce().whenComplete(() => _reloading = null);

  Future<AssetCatalog?> _reloadOnce() async {
    final request = load;
    if (request == null || isClosed) return null;
    emit((catalog: state.catalog, loading: true, failed: false));
    try {
      AssetCatalog catalog;
      do {
        _invalidated = false;
        catalog = await request();
      } while (_invalidated && !isClosed);
      if (!isClosed) emit((catalog: catalog, loading: false, failed: false));
      return catalog;
    } catch (_) {
      if (!isClosed) {
        emit((catalog: state.catalog, loading: false, failed: true));
        if (_invalidated) return _reloadOnce();
      }
      return null;
    }
  }

  Widget content(
    Widget Function(AssetCatalog?) builder, {
    Widget Function(Widget)? wrapUnavailable,
  }) => ShellCatalogContent(
    controller: this,
    builder: builder,
    wrapUnavailable: wrapUnavailable,
  );
}

class ShellCatalogContent extends StatelessWidget {
  const ShellCatalogContent({
    super.key,
    required this.controller,
    required this.builder,
    this.wrapUnavailable,
  });

  final ShellCatalogController controller;
  final Widget Function(AssetCatalog?) builder;
  final Widget Function(Widget)? wrapUnavailable;

  Widget _unavailable(Widget child) => wrapUnavailable?.call(child) ?? child;

  @override
  Widget build(BuildContext context) {
    if (controller.load == null) return builder(controller.state.catalog);
    return BlocBuilder<ShellCatalogController, CatalogState>(
      bloc: controller,
      builder: (context, state) {
        if (state.catalog case final available?) return builder(available);
        if (state.loading) {
          return _unavailable(const Center(child: CircularProgressIndicator()));
        }
        if (state.failed) {
          return _unavailable(
            RefreshIndicator(
              onRefresh: controller.reload,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: TextButton(
                        onPressed: controller.reload,
                        child: const Text('Không tải được danh mục. Thử lại'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return builder(null);
      },
    );
  }
}
