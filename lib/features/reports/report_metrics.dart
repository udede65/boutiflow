import '../../core/localization/app_localizations.dart';
import '../../core/models/entities.dart';
import '../../services/ical_import_service.dart';

/// Calendar-based report helpers shared by the reports screen and
/// `BoutiFlowService.fetchReports`. Everything works on calendar dates so that
/// check-in times and daylight-saving shifts never change a night count.

DateTime reportDateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

/// Calendar days from [from] to [to], ignoring the time of day and DST.
int calendarDaysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays;

/// The calendar dates a stay occupies its room.
///
/// Overnight stays occupy every night from the check-in date up to, but not
/// including, the check-out date. Hourly (or same-day) stays occupy each date
/// they touch exactly once.
List<DateTime> occupiedStayDates(
  DateTime checkIn,
  DateTime checkOut, {
  bool isHourly = false,
}) {
  final first = reportDateOnly(checkIn);
  var count = 0;
  if (isHourly) {
    final last = checkOut.isAfter(checkIn)
        ? checkOut.subtract(const Duration(microseconds: 1))
        : checkIn;
    count = calendarDaysBetween(first, last) + 1;
  } else {
    count = calendarDaysBetween(first, checkOut);
  }
  if (count < 1) count = 1;
  return [
    for (var i = 0; i < count; i++)
      DateTime(first.year, first.month, first.day + i),
  ];
}

/// A provisional hold whose deadline has passed no longer occupies a room.
bool isExpiredHold(DateTime? holdUntil, DateTime now) =>
    holdUntil != null && !holdUntil.isAfter(now);

/// iCal "Not available" / blocked events are stored as bookings so they keep
/// blocking availability, but they are not real reservations.
bool isCalendarBlockBooking(Booking booking) => isCalendarBlock(
      source: booking.source,
      priceTotal: booking.priceTotal,
      guestName: booking.guest.name,
    );

/// Bookings that represent a real reservation for counts, revenue and source
/// statistics: not cancelled, not an expired hold and not an iCal block.
bool isReportableBooking(Booking booking, DateTime now) =>
    booking.status != BookingStatus.cancelled &&
    !isExpiredHold(booking.holdUntil, now) &&
    !isCalendarBlockBooking(booking);

class ReportStay {
  ReportStay({
    required this.roomId,
    required DateTime checkIn,
    required DateTime checkOut,
    this.isHourly = false,
    this.priceTotal,
  }) : dates = occupiedStayDates(checkIn, checkOut, isHourly: isHourly);

  factory ReportStay.fromBooking(Booking booking) => ReportStay(
        roomId: booking.room.id,
        checkIn: booking.checkIn,
        checkOut: booking.checkOut,
        isHourly: booking.isHourly,
        priceTotal: booking.priceTotal,
      );

  final String roomId;
  final bool isHourly;
  final double? priceTotal;

  /// Occupied calendar dates (see [occupiedStayDates]).
  final List<DateTime> dates;

  /// Room-days sold; an hourly stay counts as one day per date it touches.
  int get units => dates.length;

  bool get isPriced =>
      priceTotal != null && priceTotal!.isFinite && priceTotal! > 0;

  int unitsInRange(DateTime start, DateTime endExclusive) {
    final from = reportDateOnly(start);
    final to = reportDateOnly(endExclusive);
    return dates.where((d) => !d.isBefore(from) && d.isBefore(to)).length;
  }

  /// Share of the price earned on dates inside the period (pro-rata per night).
  double revenueInRange(DateTime start, DateTime endExclusive) {
    if (!isPriced || units == 0) return 0;
    return priceTotal! * unitsInRange(start, endExclusive) / units;
  }
}

/// Days of a period as calendar dates (DST-safe).
List<DateTime> periodDates(DateTime start, DateTime endExclusive) {
  final first = reportDateOnly(start);
  final count = calendarDaysBetween(first, endExclusive);
  return [
    for (var i = 0; i < count; i++)
      DateTime(first.year, first.month, first.day + i),
  ];
}

/// Occupancy % for each of [days]: distinct occupied rooms / total rooms,
/// capped at 100.
List<double> dailyOccupancy(
  Iterable<ReportStay> stays, {
  required int totalRooms,
  required List<DateTime> days,
  Set<String>? roomIds,
}) {
  if (totalRooms <= 0) return List.filled(days.length, 0.0);
  final wanted = {for (final d in days) reportDateOnly(d)};
  final occupied = <DateTime, Set<String>>{};
  for (final stay in stays) {
    if (roomIds != null && !roomIds.contains(stay.roomId)) continue;
    for (final date in stay.dates) {
      if (wanted.contains(date)) {
        (occupied[date] ??= <String>{}).add(stay.roomId);
      }
    }
  }
  return [
    for (final d in days)
      ((occupied[reportDateOnly(d)]?.length ?? 0) / totalRooms * 100)
          .clamp(0, 100)
          .toDouble(),
  ];
}

/// Occupancy % over a whole period: occupied room-days / available room-days.
double periodOccupancy(
  Iterable<ReportStay> stays, {
  required int totalRooms,
  required DateTime start,
  required DateTime endExclusive,
  Set<String>? roomIds,
}) {
  final days = periodDates(start, endExclusive);
  if (days.isEmpty || totalRooms <= 0) return 0;
  final daily = dailyOccupancy(
    stays,
    totalRooms: totalRooms,
    days: days,
    roomIds: roomIds,
  );
  return daily.reduce((a, b) => a + b) / days.length;
}

/// Canonical fuel level key ('empty', 'quarter', 'half', 'full') for stored
/// values such as 'fuelFull', 'Full', '1/2'. Unknown values are returned as is.
String normalizeFuelLevel(String level) {
  final key = level.trim().toLowerCase().replaceFirst(RegExp(r'^fuel'), '');
  switch (key) {
    case 'empty':
    case '0':
    case '0/4':
      return 'empty';
    case 'quarter':
    case '1/4':
      return 'quarter';
    case 'half':
    case '1/2':
    case '2/4':
      return 'half';
    case 'threequarter':
    case 'threequarters':
    case '3/4':
      return 'threeQuarter';
    case 'full':
    case '4/4':
      return 'full';
    default:
      return level.trim();
  }
}

/// Localized label for a stored fuel level ('fuelFull', 'Full', 'half', ...).
String fuelLevelLabel(String level, AppLocalizations l10n) {
  const keys = {
    'empty': 'fuelEmpty',
    'quarter': 'fuelQuarter',
    'half': 'fuelHalf',
    'full': 'fuelFull',
  };
  final normalized = normalizeFuelLevel(level);
  if (normalized == 'threeQuarter') return '3/4';
  final key = keys[normalized];
  return key == null ? level : l10n.t(key);
}

/// RFC 4180 field escaping: quote fields containing a comma, quote, CR or LF
/// and double any embedded quotes.
String csvField(Object? value) {
  final text = value?.toString() ?? '';
  if (text.contains(RegExp(r'[",\r\n]'))) {
    return '"${text.replaceAll('"', '""')}"';
  }
  return text;
}

/// One CSV record (no trailing line break).
String csvRow(Iterable<Object?> fields) => fields.map(csvField).join(',');
