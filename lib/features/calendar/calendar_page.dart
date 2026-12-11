import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/models/entities.dart';
import '../../providers/booking_providers.dart';
import '../../state/app_state.dart';
import 'calendar_grid.dart';
import 'calendar_availability.dart';
import 'availability_card.dart';
import '../../services/ical_room_import.dart';
import '../../services/ical_service.dart';
import '../../services/ical_import_service.dart';
import '../../services/providers.dart';
import '../../core/theme/neo_brutalist_theme.dart';
import '../../core/services/plan_limits.dart';
import '../../core/theme/picker_theme.dart';
import '../../core/services/review_service.dart';
import '../../core/widgets/share_text.dart';
import '../../services/boutiflow_service.dart' show BookingValidationException;
import '../bookings/data/models/room_model.dart' show CleaningStatus;
import '../bookings/new_booking_gate.dart';
import '../bookings/presentation/providers/room_providers.dart';
import 'calendar_quick_actions.dart';

class CalendarPage extends ConsumerStatefulWidget {
  const CalendarPage({super.key, this.initialDate});

  final DateTime? initialDate;

  @override
  ConsumerState<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends ConsumerState<CalendarPage> {
  int _daysToShow = 7;
  final _refreshingRooms = <String>{};
  late DateTime _startDate;

  @override
  void initState() {
    super.initState();
    final date = widget.initialDate ?? DateTime.now();
    _startDate = DateTime(date.year, date.month, date.day);
  }

  @override
  void didUpdateWidget(covariant CalendarPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final date = widget.initialDate;
    if (date != null && date != oldWidget.initialDate) {
      _startDate = DateTime(date.year, date.month, date.day);
    }
  }

  void _previousPeriod() {
    setState(() {
      _startDate = _startDate.subtract(Duration(days: _daysToShow));
    });
  }

  void _nextPeriod() {
    setState(() {
      _startDate = _startDate.add(Duration(days: _daysToShow));
    });
  }

  void _jumpToToday() {
    setState(() {
      final now = DateTime.now();
      _startDate = DateTime(now.year, now.month, now.day);
    });
  }

  Future<void> _selectDate(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      builder: buildBoutiFlowPicker,
    );
    if (picked != null) {
      setState(() {
        _startDate = DateTime(picked.year, picked.month, picked.day);
      });
    }
  }

  String _formatCurrentMonthYear(BuildContext context) {
    final locale = Localizations.localeOf(context).languageCode;
    return DateFormat.yMMMM(locale).format(_startDate);
  }

  @override
  Widget build(BuildContext context) {
    final bookingsAsync = ref.watch(bookingsProvider);
    final roomsAsync = ref.watch(roomsProvider);
    final user = ref.watch(appStateProvider).user;
    final l10n = context.l10n;
    final userPlan = user?.plan ?? PlanType.free;
    final hasExtendedCalendar = PlanLimits.hasExtendedCalendar(userPlan);
    final canMoveBookings = PlanLimits.hasCalendarDragDrop(userPlan);
    final hasIcalSync = PlanLimits.hasIcalSync(userPlan);
    final currencySymbol = getCurrencySymbol(user?.currency ?? 'EUR');

    const textSecondary = NeoBrutalistTheme.grey;

    final dates = List.generate(
      _daysToShow,
      (index) => _startDate.add(Duration(days: index)),
    );

    return Scaffold(
      backgroundColor: NeoBrutalistTheme.cream,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _selectDate(context),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              l10n.upper('calendar'),
                              style: NeoBrutalistTheme.headlineLarge,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  _formatCurrentMonthYear(context).toUpperCase(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: NeoBrutalistTheme.bodyMedium.copyWith(
                                    color: textSecondary,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.arrow_drop_down_rounded,
                                color: textSecondary,
                                size: 20,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.today_rounded, color: NeoBrutalistTheme.black),
                        onPressed: _jumpToToday,
                        tooltip: l10n.t('today'),
                      ),
                      IconButton(
                        icon: const Icon(Icons.calendar_month_outlined, color: NeoBrutalistTheme.black),
                        onPressed: () => _selectDate(context),
                        tooltip: l10n.t('selectDate'),
                      ),
                      if (!hasExtendedCalendar)
                        InkWell(
                          onTap: () => context.push('/paywall'),
                          borderRadius: BorderRadius.circular(100),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: NeoBrutalistTheme.yellow,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                  color: NeoBrutalistTheme.black, width: 2),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.star_rounded,
                                    size: 14, color: NeoBrutalistTheme.black),
                                const SizedBox(width: 4),
                                Text(
                                  l10n.upper('premiumFeature'),
                                  style: NeoBrutalistTheme.labelLarge
                                      .copyWith(fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),

            // Date Range Controls
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  GestureDetector(
                    onTap: _previousPeriod,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: NeoBrutalistTheme.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: NeoBrutalistTheme.black, width: 2),
                      ),
                      child: const Icon(Icons.chevron_left_rounded,
                          color: NeoBrutalistTheme.black),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: NeoBrutalistTheme.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: NeoBrutalistTheme.black, width: 2),
                      ),
                      child: Row(
                        children: [
                          for (final (days, label) in const [
                            (1, 'dayShort'),
                            (3, 'threeDaysShort'),
                            (7, 'weekShort'),
                            (30, 'monthShort'),
                          ])
                            Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  if (!PlanLimits.canUseCalendarRange(userPlan, days)) {
                                    context.push('/paywall');
                                    return;
                                  }
                                  setState(() => _daysToShow = days);
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _daysToShow == days
                                        ? NeoBrutalistTheme.orange
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      l10n.t(label),
                                      style: NeoBrutalistTheme.labelLarge.copyWith(
                                        color: _daysToShow == days
                                            ? NeoBrutalistTheme.white
                                            : NeoBrutalistTheme.grey,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  GestureDetector(
                    onTap: _nextPeriod,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: NeoBrutalistTheme.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: NeoBrutalistTheme.black, width: 2),
                      ),
                      child: const Icon(Icons.chevron_right_rounded,
                          color: NeoBrutalistTheme.black),
                    ),
                  ),
                ],
              ),
            ),

            // Calendar Content
            Expanded(
              child: bookingsAsync.when(
                data: (bookings) => roomsAsync.when(
                  data: (rooms) {
                    if (rooms.isEmpty) {
                      return Center(
                          child: Text(l10n.t('noRooms'),
                              style: const TextStyle(color: NeoBrutalistTheme.grey)));
                    }
                    return CalendarGrid(
                      rooms: rooms,
                      bookings: bookings,
                      dates: dates,
                      currencySymbol: currencySymbol,
                      cellWidth: _daysToShow == 1
                          ? 200
                          : (_daysToShow <= 3 ? 100 : 70),
                      onBookingMove: (booking, newRoom, newStartDate) async {
                        if (!canMoveBookings) {
                          context.push('/paywall');
                          return;
                        }

                        // Calculate new check-out based on duration
                        final duration =
                            booking.checkOut.difference(booking.checkIn);
                        final newCheckOut = newStartDate.add(duration);

                        try {
                          await ref
                              .read(boutiFlowServiceProvider)
                              .updateBooking(
                                booking.copyWith(
                                  room: newRoom,
                                  checkIn: newStartDate,
                                  checkOut: newCheckOut,
                                ),
                              );
                          ref.invalidate(bookingsProvider);
                          ref.invalidate(dashboardProvider);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content:
                                      Text(l10n.t('bookingMovedSuccessfully'))),
                            );
                          }
                        } catch (e) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text(l10n.tf(
                                      'failedToMoveBooking', {'error': e}))),
                            );
                          }
                        }
                      },
                      onRoomTap: (room) => _showRoomActions(
                        room,
                        bookings,
                        hasIcalSync,
                      ),
                      onNewBooking: (room, date) => openNewBookingForm(
                        context,
                        ref,
                        extra: {'roomId': room.id, 'date': date},
                      ),
                      onToggleMaintenance: _toggleMaintenance,
                      onQuickCheckIn: (booking) =>
                          _quickStatusChange(booking, BookingStatus.checkedIn),
                      onQuickCheckOut: _confirmQuickCheckOut,
                      onShareBooking: _shareBookingViaWhatsApp,
                    );
                  },
                  loading: () =>
                      const Center(child: CircularProgressIndicator.adaptive()),
                  error: (e, s) => _CalendarLoadError(
                      onRetry: () => ref.invalidate(roomsProvider)),
                ),
                loading: () =>
                    const Center(child: CircularProgressIndicator.adaptive()),
                error: (e, s) => _CalendarLoadError(
                    onRetry: () => ref.invalidate(bookingsProvider)),
              ),
            ),

            // Color Legend
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: NeoBrutalistTheme.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: NeoBrutalistTheme.black, width: 2),
                  boxShadow: const [
                    BoxShadow(
                      color: NeoBrutalistTheme.black,
                      offset: Offset(2, 2),
                    )
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.t('calendarLegendTitle').toUpperCase(),
                      style: NeoBrutalistTheme.labelLarge.copyWith(fontSize: 10),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(child: _buildLegendItem(NeoBrutalistTheme.yellow, l10n.t('reserved'))),
                        const SizedBox(width: 8),
                        Expanded(child: _buildLegendItem(NeoBrutalistTheme.green, l10n.t('checkedIn'))),
                        const SizedBox(width: 8),
                        Expanded(child: _buildLegendItem(NeoBrutalistTheme.grey, l10n.t('checkedOut'))),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegendItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: NeoBrutalistTheme.black, width: 1.5),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: NeoBrutalistTheme.bodyMedium.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Future<void> _showRoomActions(
    Room room,
    List<Booking> bookings,
    bool hasIcalSync,
  ) async {
    final l10n = context.l10n;
    final savedUrl = hasIcalSync
        ? await icalImportServiceProvider.getIcalUrl(room.id)
        : null;
    final lastRefresh = savedUrl == null
        ? null
        : await icalImportServiceProvider.getLastRefresh(room.id, savedUrl);
    final autoRefresh = savedUrl != null && await icalImportServiceProvider.isAutoRefreshEnabled(room.id);
    if (!mounted) return;
    final refreshLabel = lastRefresh == null
        ? l10n.t('icalNotRefreshed')
        : l10n.tf('icalLastRefresh', {
            'date': DateFormat.yMMMd(l10n.locale.languageCode)
                .add_jm()
                .format(lastRefresh.at),
          });

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: NeoBrutalistTheme.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: NeoBrutalistTheme.black, width: 3),
      ),
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(room.name, style: NeoBrutalistTheme.titleLarge),
              ),
              ListTile(
                leading: const Icon(Icons.ios_share),
                title: Text(l10n.t('shareAvailability')),
                onTap: () {
                  Navigator.pop(sheet);
                  _shareAvailability(room);
                },
              ),
              if (savedUrl != null)
                ListTile(
                  leading: const Icon(Icons.sync),
                  title: Text(l10n.t('icalRefresh')),
                  subtitle: Text(
                    lastRefresh != null && lastRefresh.conflicts > 0
                        ? '$refreshLabel\n${l10n.tf('icalLastConflicts', {'count': lastRefresh.conflicts})}'
                        : refreshLabel,
                  ),
                  enabled: !_refreshingRooms.contains(room.id),
                  onTap: () {
                    Navigator.pop(sheet);
                    _refreshRoom(room, savedUrl);
                  },
                ),
              if (savedUrl != null)
                SwitchListTile(
                    value: autoRefresh,
                    title: Text(l10n.t('icalAutoRefresh')),
                    subtitle: Text(l10n.t('icalForegroundNotice')),
                    onChanged: (enabled) async {
                      await icalImportServiceProvider.setAutoRefreshEnabled(room.id, enabled);
                      if (!sheet.mounted || !mounted) return;
                      Navigator.pop(sheet);
                      if (enabled) await _refreshRoom(room, savedUrl);
                    },
                ),
              ListTile(
                leading: const Icon(Icons.cloud_download),
                title: Text(l10n.t('icalImportTitle')),
                subtitle: Text(l10n.t('icalImportSubtitle')),
                enabled: !_refreshingRooms.contains(room.id),
                onTap: () async {
                  final url = await _askCalendarUrl(sheet, savedUrl);
                  if (!mounted || !sheet.mounted || url == null) return;
                  Navigator.pop(sheet);
                  await _refreshRoom(room, url);
                },
              ),
              ListTile(
                leading: const Icon(Icons.calendar_today),
                title: Text(l10n.t('icalExportTitle')),
                subtitle: Text(l10n.t('icalExportSubtitle')),
                onTap: () async {
                  Navigator.pop(sheet);
                  if (!hasIcalSync) {
                    context.push('/paywall');
                    return;
                  }
                  try {
                    await icalServiceProvider.exportRoomCalendar(
                      room,
                      bookings.where((booking) => booking.room.id == room.id).toList(),
                    );
                  } catch (error) {
                    if (mounted) _showCalendarMessage(l10n.tf('icalExportFailed', {'error': error}));
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<String?> _askCalendarUrl(BuildContext sheet, String? savedUrl) async {
    if (!PlanLimits.hasIcalSync(ref.read(appStateProvider).user?.plan ?? PlanType.free)) {
      Navigator.pop(sheet);
      context.push('/paywall');
      return null;
    }
    final l10n = context.l10n;
    var url = savedUrl ?? '';
    return showDialog<String>(
      context: sheet,
      builder: (dialog) => AlertDialog(
        backgroundColor: NeoBrutalistTheme.cream,
        title: Text(l10n.t('calendarImportTitle')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.t('calendarImportDescription')),
              const SizedBox(height: 8),
              Text(l10n.t('icalForegroundNotice')),
              const SizedBox(height: 16),
              TextFormField(
                initialValue: savedUrl,
                keyboardType: TextInputType.url,
                autocorrect: false,
                onChanged: (value) => url = value,
                decoration: InputDecoration(labelText: l10n.t('icalUrl')),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(l10n.t('cancel')),
          ),
          FilledButton(
            onPressed: () {
              if (url.trim().isNotEmpty) Navigator.pop(dialog, url.trim());
            },
            child: Text(l10n.t('importAction')),
          ),
        ],
      ),
    );
  }

  Future<void> _refreshRoom(Room room, String url) async {
    final user = ref.read(appStateProvider).user;
    if (user == null || !PlanLimits.hasIcalSync(user.plan)) return;
    if (!_refreshingRooms.add(room.id)) return;
    final l10n = context.l10n;
    _showCalendarMessage(l10n.t('importingProcessing'));
    try {
      final result = await icalImportServiceProvider.runRoomRefresh(room.id, () => importRoomCalendar(
        calendars: icalImportServiceProvider,
        service: ref.read(boutiFlowServiceProvider),
        hotelId: user.hotelId,
        room: room,
        url: url,
        languageCode: l10n.locale.languageCode,
        fallbackGuest: l10n.t('externalGuest'),
        guestNote: (source) => l10n.tf('importedFromIcalSource', {'source': source}),
      ));
      if (result == null) {
        if (mounted) _showCalendarMessage(l10n.t('icalRefreshBusy'));
        return;
      }
      if (!mounted || ref.read(appStateProvider).user?.hotelId != user.hotelId) return;
      ref.invalidate(bookingsProvider);
      ref.invalidate(guestsProvider);
      ref.invalidate(dashboardProvider);
      final summary = l10n.tf('icalRefreshSummary', {
        'added': result.added,
        'unchanged': result.unchanged,
        'conflicts': result.conflicts,
      });
      if (result.conflictDates.isEmpty) {
        _showCalendarMessage(summary);
      } else {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        final format = DateFormat.yMMMd(l10n.locale.languageCode);
        await showDialog<void>(
          context: context,
          builder: (dialog) => AlertDialog(
            scrollable: true,
            title: Text(room.name),
            content: Text([
              summary,
              '',
              for (final dates in result.conflictDates)
                '${format.format(dates.checkIn)} – ${format.format(dates.checkOut)}',
            ].join('\n')),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: Text(l10n.t('confirm')),
              ),
            ],
          ),
        );
      }
    } catch (_) {
      if (mounted) _showCalendarMessage(l10n.t('icalRefreshFailed'));
    } finally {
      _refreshingRooms.remove(room.id);
    }
  }

  Future<void> _shareAvailability(Room room) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final last = DateTime(today.year + 3, today.month, today.day);
    final start = _startDate.isBefore(today) || !_startDate.isBefore(last)
        ? today
        : _startDate;
    final end = DateTime(start.year, start.month, start.day + 1);
    final dates = await showDateRangePicker(
      context: context,
      builder: buildBoutiFlowPicker,
      firstDate: today,
      lastDate: last,
      initialDateRange: DateTimeRange(start: start, end: end),
      helpText: context.l10n.t('availabilityDates'),
      saveText: context.l10n.t('confirm'),
    );
    if (dates == null || !mounted) return;

    final l10n = context.l10n;
    if (!dates.start.isBefore(dates.end)) {
      _showCalendarMessage(l10n.t('bookingInvalidDateRange'));
      return;
    }
    final user = ref.read(appStateProvider).user;
    if (user == null) return;
    final service = ref.read(boutiFlowServiceProvider);
    try {
      final bookings = await service.fetchBookings(user.hotelId);
      if (!mounted || ref.read(appStateProvider).user?.hotelId != user.hotelId) return;
      if (!isRoomAvailable(room.id, dates.start, dates.end, bookings)) {
        _showCalendarMessage(l10n.t('availabilityUnavailable'));
        return;
      }
      final format = DateFormat.yMMMd(l10n.locale.languageCode);
      await showAvailabilityCard(
        context,
        room: room.name,
        dates: '${format.format(dates.start)} – ${format.format(dates.end)}',
        message: l10n.tf('availabilityMessage', {
          'room': room.name,
          'arrival': format.format(dates.start),
          'departure': format.format(dates.end),
        }),
      );
    } catch (_) {
      if (mounted) _showCalendarMessage(l10n.t('availabilityCheckFailed'));
    }
  }

  void _refreshAfterQuickAction() {
    ref.invalidate(bookingsProvider);
    ref.invalidate(dashboardProvider);
    ref.invalidate(roomsProvider);
    ref.invalidate(roomListProvider);
  }

  Future<void> _quickStatusChange(Booking booking, BookingStatus status) async {
    final l10n = context.l10n;
    try {
      await ref
          .read(boutiFlowServiceProvider)
          .updateBooking(booking.copyWith(status: status));
      if (status == BookingStatus.checkedOut) {
        // Same rule as the booking form: a checked-out room needs cleaning.
        try {
          await ref
              .read(roomControllerProvider.notifier)
              .updateCleaningStatus(booking.room.id, CleaningStatus.dirty);
        } catch (_) {
          // Cleaning status is secondary; the check-out itself succeeded.
        }
      }
      _refreshAfterQuickAction();
      if (!mounted) return;
      _showCalendarMessage(status == BookingStatus.checkedOut
          ? l10n.tf('checkOutSuccessMessage', {'room': booking.room.name})
          : l10n.tf('uxGuestCheckedIn', {'guest': booking.guest.name}));
    } on BookingValidationException {
      if (mounted) _showCalendarMessage(l10n.t('bookingRoomConflict'));
    } catch (error) {
      if (mounted) {
        _showCalendarMessage(l10n.tf('errorWithMessage', {'error': error}));
      }
    }
  }

  Future<void> _confirmQuickCheckOut(Booking booking) async {
    final l10n = context.l10n;
    final unpaid = booking.paymentStatus == PaymentStatus.unpaid ||
        booking.paymentStatus == PaymentStatus.partial;
    final choice = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: NeoBrutalistTheme.cream,
        title: Text(l10n.upper('checkOutTitle')),
        content: Text([
          l10n.t('checkOutConfirmDescription'),
          if (unpaid) l10n.t('uxCheckOutUnpaidHint'),
        ].join('\n\n')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(l10n.t('cancel')),
          ),
          if (unpaid)
            TextButton(
              onPressed: () => Navigator.pop(dialog, 'open'),
              child: Text(l10n.t('uxOpenBooking')),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, 'checkout'),
            child: Text(l10n.t('checkOut')),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'open') {
      context.push('/bookings/${booking.id}');
      return;
    }
    await _quickStatusChange(booking, BookingStatus.checkedOut);
  }

  Future<void> _toggleMaintenance(Room room) async {
    final l10n = context.l10n;
    final next = nextMaintenanceStatus(room.status);
    try {
      await ref
          .read(boutiFlowServiceProvider)
          .updateRoom(room.copyWith(status: next));
      _refreshAfterQuickAction();
      if (!mounted) return;
      _showCalendarMessage(next == RoomStatus.maintenance
          ? l10n.tf('uxRoomMaintenanceOn', {'room': room.name})
          : l10n.tf('uxRoomMaintenanceOff', {'room': room.name}));
    } catch (error) {
      if (mounted) {
        _showCalendarMessage(l10n.tf('errorWithMessage', {'error': error}));
      }
    }
  }

  Future<void> _shareBookingViaWhatsApp(Booking booking) async {
    final l10n = context.l10n;
    final message = bookingWhatsAppMessage(booking, l10n);
    final phone = whatsAppPhoneDigits(booking.guest.phone);
    final uri = Uri.parse(phone == null
        ? 'https://wa.me/?text=${Uri.encodeComponent(message)}'
        : 'https://wa.me/$phone?text=${Uri.encodeComponent(message)}');
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
    if (opened) {
      await ReviewService.instance.notifyWhatsAppShared();
      return;
    }
    if (!mounted) return;
    // WhatsApp unavailable: fall back to the system share sheet.
    _showCalendarMessage(l10n.t('whatsappLaunchError'));
    await shareText(context, message);
  }

  void _showCalendarMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _CalendarLoadError extends StatelessWidget {
  const _CalendarLoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.t('uxLoadFailed'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: NeoBrutalistTheme.grey),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(l10n.t('uxRetry')),
            ),
          ],
        ),
      ),
    );
  }
}
