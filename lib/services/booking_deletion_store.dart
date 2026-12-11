import 'package:drift/drift.dart';

import '../data/database.dart';

/// Durable deletion markers: a failed/offline sync must not resurrect a booking.
class BookingDeletionStore {
  BookingDeletionStore(this.db);

  final AppDatabase db;

  Future<String?> deleteLocally(String bookingId) => db.transaction(() async {
        final booking = await (db.select(db.bookings)
              ..where((t) => t.id.equals(bookingId)))
            .getSingleOrNull();
        if (booking == null) return null;

        await db.into(db.bookingDeletions).insert(
              BookingDeletionsCompanion.insert(
                bookingId: bookingId,
                hotelId: booking.hotelId,
              ),
              mode: InsertMode.insertOrIgnore,
            );
        await (db.delete(db.payments)
              ..where((t) => t.bookingId.equals(bookingId)))
            .go();
        await (db.delete(db.bookings)..where((t) => t.id.equals(bookingId)))
            .go();
        return booking.hotelId;
      });

  Future<Set<String>> deletedIds({String? hotelId}) async {
    final query = db.select(db.bookingDeletions);
    if (hotelId != null) query.where((t) => t.hotelId.equals(hotelId));
    return (await query.get()).map((row) => row.bookingId).toSet();
  }

  Future<void> applyRemoteDeletions(
    String hotelId, {
    required Future<void> Function(List<String> bookingIds) deleteRemote,
  }) async {
    final ids = (await deletedIds(hotelId: hotelId)).toList();
    for (var offset = 0; offset < ids.length; offset += 100) {
      final end = offset + 100 < ids.length ? offset + 100 : ids.length;
      await deleteRemote(ids.sublist(offset, end));
    }
    // Keep markers after success too: older cloud snapshots or another device
    // may still contain the row. Deletes are idempotent on subsequent syncs.
  }

  /// Explicit local creation/file restore may intentionally restore an old ID.
  Future<void> forget(String bookingId, String hotelId) async {
    await (db.delete(db.bookingDeletions)
          ..where(
              (t) => t.bookingId.equals(bookingId) & t.hotelId.equals(hotelId)))
        .go();
  }
}
