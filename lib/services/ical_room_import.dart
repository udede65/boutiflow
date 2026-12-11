import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../core/models/entities.dart';
import 'boutiflow_service.dart';
import 'ical_import_service.dart';

typedef IcalRoomImportResult = ({
  int added,
  int unchanged,
  int conflicts,
  List<({DateTime checkIn, DateTime checkOut})> conflictDates,
  DateTime refreshedAt
});

Future<IcalRoomImportResult> importRoomCalendar({
  required IcalImportService calendars,
  required BoutiFlowService service,
  required String hotelId,
  required Room room,
  required String url,
  required String languageCode,
  required String fallbackGuest,
  required String Function(String source) guestNote,
  bool saveLinkedUrl = true,
}) async {
  final incoming = await calendars.fetchAndParseIcal(url, room);
  final source = calendars.calendarSource(url);
  final result = await service.db.transaction(() async {
    final existing = await service.fetchBookings(hotelId);
    final db = service.db;
    final savedIds = {
      for (final row in await (db.select(db.bookings)
            ..where((table) => table.roomId.equals(room.id)))
          .get())
        row.id: (
          status: row.status,
          checkIn: row.checkIn,
          checkOut: row.checkOut
        ),
    };
    final addedIds = <String>[];
    var unchanged = 0;
    final conflictDates = <({DateTime checkIn, DateTime checkOut})>[];
    for (final event in incoming) {
      final identity = jsonEncode([hotelId, room.id, event.id]);
      final bookingId = _calendarId('booking', identity);
      final prior = savedIds[bookingId];
      if (prior != null) {
        if (prior.status == 'cancelled' ||
            (prior.checkIn.isAtSameMomentAs(event.checkIn) &&
                prior.checkOut.isAtSameMomentAs(event.checkOut))) {
          unchanged++;
        } else {
          // A manually edited or rescheduled imported event needs review.
          conflictDates.add((checkIn: event.checkIn, checkOut: event.checkOut));
        }
        continue;
      }
      if (existing.any((booking) =>
          booking.room.id == room.id &&
          (booking.id == bookingId ||
              (booking.source == source &&
                  booking.checkIn.isAtSameMomentAs(event.checkIn) &&
                  booking.checkOut.isAtSameMomentAs(event.checkOut))))) {
        unchanged++;
        continue;
      }
      if (calendars.hasConflict(event.copyWith(id: bookingId), existing)) {
        conflictDates.add((checkIn: event.checkIn, checkOut: event.checkOut));
        continue;
      }

      final guestId = _calendarId('guest', identity);
      // A deleted booking may have left its guest record intact.
      final guest = await (db.select(db.guests)
            ..where((table) => table.id.equals(guestId)))
          .getSingleOrNull();
      if (guest == null) {
        await service.createGuest(
          hotelId: hotelId,
          id: guestId,
          name: event.guest.name.isEmpty ? fallbackGuest : event.guest.name,
          languageCode: languageCode,
          notes: guestNote(source),
        );
      }
      await service.createBooking(
        id: bookingId,
        hotelId: hotelId,
        roomId: room.id,
        guestId: guestId,
        checkIn: event.checkIn,
        checkOut: event.checkOut,
        source: source,
        notes: event.guest.notes,
        scheduleNotifications: false,
      );
      savedIds[bookingId] = (
        status: 'reserved',
        checkIn: event.checkIn,
        checkOut: event.checkOut,
      );
      existing.add(event.copyWith(id: bookingId, source: source));
      addedIds.add(bookingId);
    }
    return (
      addedIds: addedIds,
      unchanged: unchanged,
      conflictDates: conflictDates
    );
  });
  for (final bookingId in result.addedIds) {
    await service.scheduleBookingNotifications(bookingId);
  }
  final refreshedAt = DateTime.now();
  await calendars.saveRefresh(
      room.id, url, refreshedAt, result.conflictDates.length, saveLinkedUrl: saveLinkedUrl);
  return (
    added: result.addedIds.length,
    unchanged: result.unchanged,
    conflicts: result.conflictDates.length,
    conflictDates: result.conflictDates,
    refreshedAt: refreshedAt,
  );
}

// Stable UUID-shaped IDs keep repeated imports compatible with booking and guest storage.
String _calendarId(String kind, String identity) {
  final hex =
      sha256.convert(utf8.encode('boutiflow:ical:$kind:$identity')).toString();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-8${hex.substring(13, 16)}-'
      '8${hex.substring(17, 20)}-${hex.substring(20, 32)}';
}
