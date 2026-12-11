import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/models/entities.dart';
import '../../core/theme/app_system_ui.dart';
import '../../core/theme/neo_brutalist_theme.dart';
import '../../providers/booking_providers.dart';
import '../../state/app_state.dart';
import '../finance/finance_calculations.dart';
import '../finance/payments_page.dart' show paymentsProvider;

class TodayTasksPage extends ConsumerWidget {
  const TodayTasksPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final bookings = ref.watch(bookingsProvider);
    final rooms = ref.watch(roomsProvider);
    final payments = ref.watch(paymentsProvider);
    final user = ref.watch(appStateProvider).user;
    final now = DateTime.now();
    final endOfDay = DateTime(now.year, now.month, now.day + 1);
    final money = NumberFormat.simpleCurrency(
      locale: l10n.locale.languageCode,
      name: user?.currency ?? 'EUR',
    );
    final date = DateFormat.yMMMd(l10n.locale.languageCode).add_jm();

    final ledger = <String, List<Payment>>{};
    for (final payment in payments.asData?.value ?? const <Payment>[]) {
      (ledger[payment.bookingId] ??= []).add(payment);
    }
    final entries = bookings.asData?.value ?? const <Booking>[];
    final rows = <Widget>[
      for (final booking in entries) ...[
        if (booking.status == BookingStatus.reserved &&
            booking.holdUntil == null &&
            DateUtils.isSameDay(booking.checkIn, now))
          _bookingTask(context, booking, Icons.login_rounded,
              NeoBrutalistTheme.blue, l10n.t('todayCheckIn')),
        if (booking.status == BookingStatus.checkedIn &&
            DateUtils.isSameDay(booking.checkOut, now))
          _bookingTask(context, booking, Icons.logout_rounded,
              NeoBrutalistTheme.orange, l10n.t('todayCheckOut')),
        if (booking.status == BookingStatus.reserved &&
            booking.holdUntil != null &&
            booking.holdUntil!.isBefore(endOfDay))
          _bookingTask(
              context,
              booking,
              Icons.hourglass_bottom,
              NeoBrutalistTheme.purple,
              l10n.t(booking.holdUntil!.isAfter(now)
                  ? 'bookingHoldUntil'
                  : 'holdExpired'),
              detail: date.format(booking.holdUntil!)),
        if (payments.hasValue &&
            booking.holdUntil == null &&
            (booking.paymentDueAt?.isBefore(endOfDay) ??
                (booking.status == BookingStatus.checkedIn &&
                    DateUtils.isSameDay(booking.checkOut, now))) &&
            outstandingBookingBalance(booking, ledger[booking.id] ?? const []) >
                0)
          _bookingTask(context, booking, Icons.payments_outlined,
              NeoBrutalistTheme.yellow, l10n.t('outstandingPayments'),
              detail: money.format(outstandingBookingBalance(
                  booking, ledger[booking.id] ?? const []))),
      ],
      for (final room in (rooms.asData?.value ?? []))
        if (room.status == RoomStatus.dirty)
          _TaskCard(
            icon: Icons.cleaning_services_outlined,
            accent: NeoBrutalistTheme.green,
            title: l10n.t('housekeeping'),
            subtitle: room.name,
            onTap: () => context.push('/housekeeping'),
          ),
    ];

    return Scaffold(
      backgroundColor: NeoBrutalistTheme.cream,
      appBar: AppBar(
        backgroundColor: NeoBrutalistTheme.cream,
        foregroundColor: NeoBrutalistTheme.black,
        leading: BackButton(
          color: NeoBrutalistTheme.black,
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/dashboard');
            }
          },
        ),
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        systemOverlayStyle: appStatusBarStyle,
        centerTitle: false,
        title: Text(
          l10n.t('todayTasks'),
          style: NeoBrutalistTheme.headlineMedium,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 24, 24),
          children: [
            Text(
              DateFormat.yMMMMEEEEd(l10n.locale.languageCode).format(now),
              style: NeoBrutalistTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            if (bookings.hasError || rooms.hasError || payments.hasError)
              _TaskCard(
                icon: Icons.error_outline_rounded,
                accent: NeoBrutalistTheme.orange,
                title: l10n.t('todayTasksLoadFailed'),
              )
            else if (bookings.isLoading ||
                rooms.isLoading ||
                payments.isLoading)
              const Center(
                child:
                    CircularProgressIndicator(color: NeoBrutalistTheme.black),
              )
            else if (rows.isEmpty)
              _TaskCard(
                icon: Icons.event_available_rounded,
                accent: NeoBrutalistTheme.green,
                title: l10n.t('todayTasksEmpty'),
              )
            else
              for (final row in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: row,
                ),
          ],
        ),
      ),
    );
  }

  Widget _bookingTask(
    BuildContext context,
    Booking booking,
    IconData icon,
    Color accent,
    String title, {
    String? detail,
  }) {
    return _TaskCard(
      icon: icon,
      accent: accent,
      title: title,
      subtitle: '${booking.room.name} · ${booking.guest.name}',
      detail: detail,
      onTap: () => context.push('/bookings/${Uri.encodeComponent(booking.id)}'),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.icon,
    required this.accent,
    required this.title,
    this.subtitle,
    this.detail,
    this.onTap,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String? subtitle;
  final String? detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return NeoCard(
      color: NeoBrutalistTheme.white,
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(NeoBrutalistTheme.borderRadius),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: accent,
                    border:
                        Border.all(color: NeoBrutalistTheme.black, width: 2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: NeoBrutalistTheme.black),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: NeoBrutalistTheme.titleMedium),
                      if (subtitle != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(subtitle!,
                              style: NeoBrutalistTheme.bodyMedium),
                        ),
                      if (detail != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(detail!,
                              style: NeoBrutalistTheme.titleMedium),
                        ),
                    ],
                  ),
                ),
                if (onTap != null)
                  const Icon(Icons.chevron_right_rounded,
                      color: NeoBrutalistTheme.black),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
