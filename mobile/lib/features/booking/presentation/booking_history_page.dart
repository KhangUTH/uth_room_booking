import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/features/booking/controllers/booking_controller.dart';
import 'package:uth_room_booking/features/booking/controllers/schedule_refresh_cubit.dart';
import 'package:uth_room_booking/features/booking/widgets/booking_category_tabs.dart';
import 'package:uth_room_booking/features/booking/widgets/booking_history_card.dart';
import 'package:uth_room_booking/theme/app_colors.dart';

class BookingHistoryPage extends StatefulWidget {
  const BookingHistoryPage({super.key, required this.bookings});

  final BookingController bookings;

  @override
  State<BookingHistoryPage> createState() => _BookingHistoryPageState();
}

class _BookingHistoryPageState extends State<BookingHistoryPage> {
  bool _rooms = true;
  final _refreshState = ScheduleRefreshCubit();

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _refreshState.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<ScheduleRefreshCubit, ScheduleRefreshState>(
        bloc: _refreshState,
        builder: (_, refresh) => BlocBuilder<BookingController, BookingState>(
          bloc: widget.bookings,
          builder: (_, _) => _buildPage(refresh),
        ),
      );

  Widget _buildPage(ScheduleRefreshState refresh) {
    final entries = widget.bookings
        .indicesFor(null)
        .map(widget.bookings.bookingAt)
        .where((booking) => (booking.asset.capacity > 0) == _rooms)
        .toList();

    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const DecoratedBox(
          decoration: BoxDecoration(gradient: AppColors.appBarGradient),
        ),
        title: const Text('Lịch sử đăng ký'),
        backgroundColor: AppColors.appBar,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: BookingCategoryTabs(
                options: const [(true, 'Phòng máy'), (false, 'Thiết bị')],
                selected: _rooms,
                onChanged: (rooms) => setState(() => _rooms = rooms),
              ),
            ),
            Expanded(
              child: _refreshable(
                refresh.history.loading
                    ? const Center(child: CircularProgressIndicator())
                    : refresh.history.failure != null
                    ? _message(
                        child: TextButton(
                          onPressed: _refresh,
                          child: const Text('Không tải được lịch sử. Thử lại'),
                        ),
                      )
                    : entries.isEmpty
                    ? _message(
                        child: Text(
                          _rooms
                              ? 'Bạn chưa đăng ký phòng máy.'
                              : 'Bạn chưa đăng ký thiết bị.',
                        ),
                      )
                    : ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        key: ValueKey(_rooms),
                        padding: const EdgeInsets.all(16),
                        itemCount: entries.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, index) =>
                            BookingHistoryCard(booking: entries[index]),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _refresh() => _refreshState.history(
    widget.bookings,
    silent: false,
    checkConnection: false,
  );

  Widget _refreshable(Widget child) => widget.bookings.store == null
      ? child
      : RefreshIndicator(onRefresh: _refresh, child: child);

  Widget _message({required Widget child}) => CustomScrollView(
    physics: const AlwaysScrollableScrollPhysics(),
    slivers: [
      SliverFillRemaining(hasScrollBody: false, child: Center(child: child)),
    ],
  );
}
