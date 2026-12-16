import 'package:intl/intl.dart';

import '../../core/localization/app_localizations.dart';
import '../bookings/data/models/booking_model.dart';
import '../bookings/data/models/room_model.dart';

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Plain-text cleaning list for today, meant to be sent to a cleaner over
/// WhatsApp. Lists rooms that need cleaning (marked dirty or with a check-out
/// today) and rooms with a guest arriving today.
String buildCleaningListText({
  required AppLocalizations l10n,
  required List<RoomModel> rooms,
  required List<BookingModel> bookings,
  required DateTime now,
}) {
  final active =
      bookings.where((b) => b.status != BookingStatus.cancelled).toList();
  bool checkoutToday(RoomModel r) =>
      active.any((b) => b.roomId == r.id && _sameDay(b.checkOut, now));
  bool arrivalToday(RoomModel r) =>
      active.any((b) => b.roomId == r.id && _sameDay(b.checkIn, now));

  final toClean = rooms
      .where((r) => r.cleaningStatus == CleaningStatus.dirty || checkoutToday(r))
      .toList();
  final arrivals = rooms.where(arrivalToday).toList();

  String date;
  try {
    date = DateFormat.MMMd(l10n.locale.languageCode).format(now);
  } catch (_) {
    date = DateFormat.MMMd().format(now);
  }

  final lines = <String>[l10n.tf('cleaningListTitle', {'date': date}), ''];
  if (toClean.isEmpty) {
    lines.add(l10n.t('cleaningListNothing'));
  } else {
    lines.add(l10n.t('cleaningListToClean'));
    for (final r in toClean) {
      final notes = <String>[
        if (checkoutToday(r)) l10n.t('cleaningListCheckoutToday'),
        if (arrivalToday(r)) '⚡ ${l10n.t('cleaningListArrivalToday')}',
      ];
      lines.add('• ${r.name}${notes.isEmpty ? '' : ' — ${notes.join(', ')}'}');
    }
  }
  if (arrivals.isNotEmpty) {
    lines
      ..add('')
      ..add(l10n.t('cleaningListArrivals'));
    for (final r in arrivals) {
      lines.add('• ${r.name}');
    }
  }
  lines
    ..add('')
    ..add(l10n.t('cleaningListFooter'));
  return lines.join('\n');
}
