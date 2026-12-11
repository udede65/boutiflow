import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/models/entities.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/neo_brutalist_theme.dart';

class CalendarGrid extends StatefulWidget {
  const CalendarGrid({
    super.key,
    required this.rooms,
    required this.bookings,
    required this.dates,
    required this.currencySymbol,
    this.cellWidth = 100,
    this.cellHeight = 60,
    this.roomColumnWidth = 120,
    this.onBookingMove,
    this.onRoomTap,
    this.onNewBooking,
    this.onToggleMaintenance,
    this.onQuickCheckIn,
    this.onQuickCheckOut,
    this.onShareBooking,
  });

  final List<Room> rooms;
  final List<Booking> bookings;
  final List<DateTime> dates;
  final String currencySymbol;
  final double cellWidth;
  final double cellHeight;
  final double roomColumnWidth;
  final Function(Booking, Room, DateTime)? onBookingMove;
  final Function(Room)? onRoomTap;
  final void Function(Room room, DateTime date)? onNewBooking;
  final void Function(Room room)? onToggleMaintenance;
  final void Function(Booking booking)? onQuickCheckIn;
  final void Function(Booking booking)? onQuickCheckOut;
  final void Function(Booking booking)? onShareBooking;

  @override
  State<CalendarGrid> createState() => _CalendarGridState();
}

class _CalendarGridState extends State<CalendarGrid> {
  late ScrollController _headerHorizontalController;
  late ScrollController _roomVerticalController;
  late ScrollController _gridHorizontalController;
  late ScrollController _gridVerticalController;

  @override
  void initState() {
    super.initState();
    _headerHorizontalController = ScrollController();
    _roomVerticalController = ScrollController();
    _gridHorizontalController = ScrollController();
    _gridVerticalController = ScrollController();

    // Link Horizontal Controllers
    _headerHorizontalController.addListener(() {
      if (_headerHorizontalController.hasClients &&
          _gridHorizontalController.hasClients) {
        if (_headerHorizontalController.offset !=
            _gridHorizontalController.offset) {
          _gridHorizontalController.jumpTo(_headerHorizontalController.offset);
        }
      }
    });
    _gridHorizontalController.addListener(() {
      if (_headerHorizontalController.hasClients &&
          _gridHorizontalController.hasClients) {
        if (_gridHorizontalController.offset !=
            _headerHorizontalController.offset) {
          _headerHorizontalController.jumpTo(_gridHorizontalController.offset);
        }
      }
    });

    // Link Vertical Controllers
    _roomVerticalController.addListener(() {
      if (_roomVerticalController.hasClients &&
          _gridVerticalController.hasClients) {
        if (_roomVerticalController.offset != _gridVerticalController.offset) {
          _gridVerticalController.jumpTo(_roomVerticalController.offset);
        }
      }
    });
    _gridVerticalController.addListener(() {
      if (_roomVerticalController.hasClients &&
          _gridVerticalController.hasClients) {
        if (_gridVerticalController.offset != _roomVerticalController.offset) {
          _roomVerticalController.jumpTo(_gridVerticalController.offset);
        }
      }
    });
  }

  @override
  void dispose() {
    _headerHorizontalController.dispose();
    _roomVerticalController.dispose();
    _gridHorizontalController.dispose();
    _gridVerticalController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final borderColor = NeoBrutalistTheme.black;
    final bgSurface = Colors.transparent;
    final textPrimary = NeoBrutalistTheme.black;
    final textSecondary = NeoBrutalistTheme.black.withOpacity(0.7);
    final textMuted = NeoBrutalistTheme.black.withOpacity(0.5);

    return Column(
      children: [
        // 1. Header Row (Corner + Dates)
        SizedBox(
          height: 60,
          child: Row(
            children: [
              // Top Left Corner (Fixed)
              Container(
                width: widget.roomColumnWidth,
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: NeoBrutalistTheme.black, width: 1.5),
                    right: BorderSide(color: NeoBrutalistTheme.black, width: 1.5),
                  ),
                  color: NeoBrutalistTheme.cream,
                ),
                alignment: Alignment.center,
                child: Text(
                  l10n.t('rooms').toUpperCase(),
                  style: NeoBrutalistTheme.labelLarge.copyWith(fontSize: 12),
                ),
              ),
              // Dates Header (Scrolls Horizontally)
              Expanded(
                child: SingleChildScrollView(
                  controller: _headerHorizontalController,
                  scrollDirection: Axis.horizontal,
                  physics: const ClampingScrollPhysics(),
                  child: Row(
                    children: widget.dates.map((date) {
                      final isWeekend = date.weekday == 6 || date.weekday == 7;
                      final isToday = _isSameDay(date, DateTime.now());
                      return Container(
                        width: widget.cellWidth,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isToday
                              ? NeoBrutalistTheme.orange.withOpacity(0.05)
                              : (isWeekend
                                  ? NeoBrutalistTheme.yellow.withOpacity(0.02)
                                  : bgSurface),
                          border: const Border(
                            bottom: BorderSide(color: NeoBrutalistTheme.black, width: 1.5),
                            right: BorderSide(color: NeoBrutalistTheme.black, width: 1.5),
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: isToday
                                  ? BoxDecoration(
                                      color: NeoBrutalistTheme.orange,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: NeoBrutalistTheme.black, width: 1.5),
                                      boxShadow: NeoBrutalistTheme.brutalistShadowSmall,
                                    )
                                  : null,
                              child: Text(
                                '${date.day}',
                                style: NeoBrutalistTheme.titleMedium.copyWith(
                                  fontSize: 14,
                                  color: isToday ? NeoBrutalistTheme.white : textPrimary,
                                  height: 1.1,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _weekdayName(context, date),
                              style: NeoBrutalistTheme.labelSmall.copyWith(
                                fontSize: 10,
                                color: isToday
                                    ? NeoBrutalistTheme.orange
                                    : (isWeekend
                                        ? NeoBrutalistTheme.red
                                        : textSecondary),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            ],
          ),
        ),

        // 2. Body (Rooms + Grid)
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Room Column (Scrolls Vertically)
              SizedBox(
                width: widget.roomColumnWidth,
                child: SingleChildScrollView(
                  controller: _roomVerticalController,
                  physics: const ClampingScrollPhysics(),
                  child: Column(
                    children: [
                      ...widget.rooms
                          .map((room) => InkWell(
                                onTap: () => widget.onRoomTap?.call(room),
                                child: Container(
                                  height: widget.cellHeight,
                                  alignment: Alignment.centerLeft,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12),
                                  decoration: const BoxDecoration(
                                    color: NeoBrutalistTheme.white,
                                    border: Border(
                                      bottom: BorderSide(
                                          color: NeoBrutalistTheme.black,
                                          width: 1.5),
                                      right: BorderSide(
                                          color: NeoBrutalistTheme.black,
                                          width: 1.5),
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          if (room.status ==
                                              RoomStatus.maintenance) ...[
                                            Tooltip(
                                              message: l10n.t('maintenance'),
                                              child: const Icon(
                                                Icons.build_rounded,
                                                size: 12,
                                                color: NeoBrutalistTheme.red,
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                          ],
                                          Flexible(
                                            child: Text(
                                              room.name,
                                              style: NeoBrutalistTheme
                                                  .titleMedium
                                                  .copyWith(
                                                fontSize: 13,
                                                height: 1.1,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (room.type != null) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          room.type!.name,
                                          style: NeoBrutalistTheme.bodySmall
                                              .copyWith(
                                            color: NeoBrutalistTheme.grey,
                                            fontSize: 9,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ))
                          .toList(),
                      const SizedBox(height: 16), // Bottom breathing room
                    ],
                  ),
                ),
              ),

              // Grid Content (Scrolls Both Ways)
              Expanded(
                child: SingleChildScrollView(
                  controller: _gridVerticalController,
                  physics: const ClampingScrollPhysics(),
                  child: SingleChildScrollView(
                    controller: _gridHorizontalController,
                    scrollDirection: Axis.horizontal,
                    physics: const ClampingScrollPhysics(),
                    child: Column(
                      children: [
                        ...widget.rooms.map((room) {
                          return Row(
                            children: widget.dates.map((date) {
                              final booking = _findBooking(room, date);
                              final isWeekend =
                                  date.weekday == 6 || date.weekday == 7;

                              return GestureDetector(
                                onTap: () {
                                  if (booking != null) {
                                    _showBookingOptions(context, booking);
                                  } else {
                                    _showEmptySlotOptions(context, room, date);
                                  }
                                },
                                onLongPress: () {
                                  // Start drag logic if needed
                                },
                                child: DragTarget<Booking>(
                                  onWillAccept: (data) =>
                                      data != null && data.room.id != room.id ||
                                      _isDifferentDate(data, date),
                                  onAccept: (data) {
                                    widget.onBookingMove
                                        ?.call(data, room, date);
                                  },
                                  builder:
                                      (context, candidateData, rejectedData) {
                                    final isHovered = candidateData.isNotEmpty;

                                    return Semantics(
                                      label: booking != null
                                          ? l10n.tf('bookingSemanticLabel', {
                                              'guest': booking.guest.name,
                                              'room': room.name,
                                              'date':
                                                  _formatDate(context, date),
                                            })
                                          : l10n.tf('availableSemanticLabel', {
                                              'room': room.name,
                                              'date':
                                                  _formatDate(context, date),
                                            }),
                                      hint: booking != null
                                          ? l10n.t('doubleTapToEdit')
                                          : l10n.t('doubleTapToCreateBooking'),
                                      child: Container(
                                        width: widget.cellWidth,
                                        height: widget.cellHeight,
                                        decoration: BoxDecoration(
                                          color: isHovered
                                              ? NeoBrutalistTheme.blue.withOpacity(0.1)
                                              : (isWeekend
                                                  ? NeoBrutalistTheme.yellow.withOpacity(0.04)
                                                  : Colors.transparent),
                                          border: const Border(
                                            bottom: BorderSide(
                                                color: NeoBrutalistTheme.black,
                                                width: 1.5),
                                            right: BorderSide(
                                                color: NeoBrutalistTheme.black,
                                                width: 1.5),
                                          ),
                                        ),
                                        child: booking != null
                                            ? _buildBookingCell(booking)
                                            : null,
                                      ),
                                    );
                                  },
                                ),
                              );
                            }).toList(),
                          );
                        }).toList(),
                        const SizedBox(
                            height: 16), // Bottom breathing room
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBookingCell(Booking booking) {
    Color color;
    switch (booking.status) {
      case BookingStatus.checkedIn:
        color = NeoBrutalistTheme.green;
        break;
      case BookingStatus.checkedOut:
        color = NeoBrutalistTheme.grey;
        break;
      case BookingStatus.cancelled:
        color = NeoBrutalistTheme.red;
        break;
      case BookingStatus.reserved:
      default:
        color = NeoBrutalistTheme.yellow;
    }

    return Draggable<Booking>(
      data: booking,
      feedback: Material(
        color: Colors.transparent,
        child: Container(
          width: widget.cellWidth - 8,
          height: widget.cellHeight - 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: NeoBrutalistTheme.black, width: 2),
            boxShadow: const [
              BoxShadow(
                color: NeoBrutalistTheme.black,
                offset: Offset(2, 2),
                blurRadius: 0,
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Padding(
            padding: const EdgeInsets.all(4.0),
            child: Text(
              booking.guest.name,
              style: NeoBrutalistTheme.titleMedium.copyWith(fontSize: 11),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
      childWhenDragging: Container(
        margin: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: color.withOpacity(0.2),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: NeoBrutalistTheme.black.withOpacity(0.3),
            width: 2,
          ),
        ),
      ),
      child: Container(
        margin: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: NeoBrutalistTheme.black, width: 2),
          boxShadow: const [
            BoxShadow(
              color: NeoBrutalistTheme.black,
              offset: Offset(2, 2),
              blurRadius: 0,
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              booking.guest.name,
              style: NeoBrutalistTheme.titleMedium.copyWith(
                fontSize: 10,
                height: 1.1,
              ),
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            if (booking.isHourly)
              Text(
                '${booking.checkIn.hour.toString().padLeft(2, '0')}:${booking.checkIn.minute.toString().padLeft(2, '0')} - ${booking.checkOut.hour.toString().padLeft(2, '0')}:${booking.checkOut.minute.toString().padLeft(2, '0')}',
                style: NeoBrutalistTheme.labelSmall.copyWith(
                  fontSize: 7,
                  color: NeoBrutalistTheme.black.withOpacity(0.8),
                ),
                overflow: TextOverflow.ellipsis,
              )
            else if (booking.priceTotal != null)
              Text(
                '${booking.priceTotal!.toStringAsFixed(0)} ${widget.currencySymbol}',
                style: NeoBrutalistTheme.bodySmall.copyWith(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Booking? _findBooking(Room room, DateTime date) {
    // Simple check if date falls within booking range
    // Note: This is simplified. Real logic should handle multi-day spans visually better.
    // For this grid, we just show the booking on every day it spans.
    try {
      return widget.bookings.firstWhere((b) =>
          b.room.id == room.id &&
          b.status != BookingStatus.cancelled &&
          b.checkIn.isBefore(date.add(const Duration(days: 1))) &&
          b.checkOut.isAfter(date));
    } catch (_) {
      return null;
    }
  }

  bool _isDifferentDate(Booking? booking, DateTime date) {
    if (booking == null) return false;
    return !_isSameDay(booking.checkIn, date);
  }

  void _showEmptySlotOptions(BuildContext context, Room room, DateTime date) {
    final l10n = context.l10n;
    showModalBottomSheet(
      context: context,
      backgroundColor: NeoBrutalistTheme.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: NeoBrutalistTheme.black, width: 3),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Text(
                '${room.name} - ${_formatDate(context, date)}',
                style: NeoBrutalistTheme.titleLarge,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.add_circle, color: NeoBrutalistTheme.green),
              title: Text(l10n.t('newBooking'),
                  style: NeoBrutalistTheme.bodyLarge),
              onTap: () {
                Navigator.pop(context);
                final onNewBooking = widget.onNewBooking;
                if (onNewBooking != null) {
                  onNewBooking(room, date);
                } else {
                  context.push('/bookings/add',
                      extra: {'roomId': room.id, 'date': date});
                }
              },
            ),
            if (widget.onToggleMaintenance != null)
              ListTile(
                leading: Icon(
                  room.status == RoomStatus.maintenance
                      ? Icons.check_circle_outline
                      : Icons.block,
                  color: room.status == RoomStatus.maintenance
                      ? NeoBrutalistTheme.green
                      : NeoBrutalistTheme.red,
                ),
                title: Text(
                    l10n.t(room.status == RoomStatus.maintenance
                        ? 'uxEndMaintenance'
                        : 'markMaintenance'),
                    style: NeoBrutalistTheme.bodyLarge),
                onTap: () {
                  Navigator.pop(context);
                  widget.onToggleMaintenance!(room);
                },
              ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  void _showBookingOptions(BuildContext context, Booking booking) {
    final l10n = context.l10n;
    showModalBottomSheet(
      context: context,
      backgroundColor: NeoBrutalistTheme.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: NeoBrutalistTheme.black, width: 3),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Text(
                booking.holdUntil == null
                    ? booking.guest.name
                    : '${booking.guest.name} · ${l10n.t(booking.holdUntil!.isAfter(DateTime.now()) ? 'bookingHoldUntil' : 'holdExpired')}',
                style: NeoBrutalistTheme.titleLarge,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.edit, color: NeoBrutalistTheme.blue),
              title: Text(l10n.t('editBookingTitle'),
                  style: NeoBrutalistTheme.bodyLarge),
              subtitle: Text(
                  booking.isHourly
                      ? '${_formatDate(context, booking.checkIn)} • ${booking.checkIn.hour.toString().padLeft(2, '0')}:${booking.checkIn.minute.toString().padLeft(2, '0')} - ${booking.checkOut.hour.toString().padLeft(2, '0')}:${booking.checkOut.minute.toString().padLeft(2, '0')}'
                      : '${_formatDate(context, booking.checkIn)} - ${_formatDate(context, booking.checkOut)}',
                  style: NeoBrutalistTheme.bodyMedium.copyWith(color: NeoBrutalistTheme.grey)),
              onTap: () {
                Navigator.pop(context);
                context.push('/bookings/${booking.id}');
              },
            ),
            if (booking.status == BookingStatus.reserved &&
                booking.holdUntil == null &&
                widget.onQuickCheckIn != null)
              ListTile(
                leading: const Icon(Icons.login, color: NeoBrutalistTheme.green),
                title: Text(l10n.t('checkIn'),
                    style: NeoBrutalistTheme.bodyLarge),
                onTap: () {
                  Navigator.pop(context);
                  widget.onQuickCheckIn!(booking);
                },
              ),
            if (booking.status == BookingStatus.checkedIn &&
                widget.onQuickCheckOut != null)
              ListTile(
                leading: const Icon(Icons.logout, color: NeoBrutalistTheme.orange),
                title: Text(l10n.t('checkOut'),
                    style: NeoBrutalistTheme.bodyLarge),
                onTap: () {
                  Navigator.pop(context);
                  widget.onQuickCheckOut!(booking);
                },
              ),
            if (widget.onShareBooking != null)
              ListTile(
                leading: const Icon(Icons.share, color: NeoBrutalistTheme.grey),
                title: Text(l10n.t('shareViaWhatsapp'),
                    style: NeoBrutalistTheme.bodyLarge),
                onTap: () {
                  Navigator.pop(context);
                  widget.onShareBooking!(booking);
                },
              ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  String _weekdayName(BuildContext context, DateTime date) {
    final locale = Localizations.localeOf(context).languageCode;
    return DateFormat.E(locale).format(date);
  }

  String _formatDate(BuildContext context, DateTime date) {
    final locale = Localizations.localeOf(context).languageCode;
    return DateFormat.yMd(locale).format(date);
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }
}
