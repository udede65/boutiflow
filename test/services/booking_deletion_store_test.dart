import 'dart:io';

import 'package:drift/native.dart';
import 'package:drift/drift.dart' show InsertMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/data/database.dart';
import 'package:roompilot_flutter/services/booking_deletion_store.dart';

Future<void> seedBooking(AppDatabase db, String id, String hotelId) async {
  await db.into(db.hotels).insert(
      HotelsCompanion.insert(id: hotelId, name: 'Test business'),
      mode: InsertMode.insertOrIgnore);
  await db.into(db.rooms).insert(
      RoomsCompanion.insert(id: 'room-$id', hotelId: hotelId, name: 'Unit'),
      mode: InsertMode.insertOrIgnore);
  await db.into(db.guests).insert(
      GuestsCompanion.insert(id: 'guest-$id', hotelId: hotelId, name: 'Test'),
      mode: InsertMode.insertOrIgnore);
  await db.into(db.bookings).insert(BookingsCompanion.insert(
        id: id,
        hotelId: hotelId,
        roomId: 'room-$id',
        guestId: 'guest-$id',
        checkIn: DateTime(2026, 11, 1),
        checkOut: DateTime(2026, 11, 3),
      ));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('delete removes booking/payment and atomically retains a marker',
      () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await seedBooking(db, 'a', 'hotel-a');
    await db.into(db.payments).insert(PaymentsCompanion.insert(
          id: 'payment-a',
          bookingId: 'a',
          amount: 50,
          date: DateTime(2026, 11),
        ));
    final store = BookingDeletionStore(db);
    expect(await store.deleteLocally('a'), 'hotel-a');
    expect(await db.select(db.bookings).get(), isEmpty);
    expect(await db.select(db.payments).get(), isEmpty);
    expect(await store.deletedIds(hotelId: 'hotel-a'), {'a'});
    expect(await store.deleteLocally('a'), isNull);
    expect(await store.deletedIds(hotelId: 'hotel-a'), {'a'});
  });

  test('offline deletion survives reopening and retries only its business',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('boutiflow-deletion-');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/test.sqlite');
    var db = AppDatabase(NativeDatabase(file));
    await seedBooking(db, 'a', 'hotel-a');
    await seedBooking(db, 'b', 'hotel-b');
    var store = BookingDeletionStore(db);
    await store.deleteLocally('a');
    await store.deleteLocally('b');
    await expectLater(
      store.applyRemoteDeletions('hotel-a', deleteRemote: (_) async {
        throw const SocketException('offline');
      }),
      throwsA(isA<SocketException>()),
    );
    await db.close();

    db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    store = BookingDeletionStore(db);
    final deleted = <String>[];
    await store.applyRemoteDeletions('hotel-a', deleteRemote: (id) async {
      deleted.addAll(id);
    });
    expect(deleted, ['a']);
    // A stale cloud snapshot must remain hidden even after successful deletion.
    expect(await store.deletedIds(hotelId: 'hotel-a'), {'a'});
    expect(await store.deletedIds(hotelId: 'hotel-b'), {'b'});
  });

  test('explicit local restore can clear a marker only for its business',
      () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await seedBooking(db, 'a', 'hotel-a');
    final store = BookingDeletionStore(db);
    await store.deleteLocally('a');
    await store.forget('a', 'hotel-b');
    expect(await store.deletedIds(hotelId: 'hotel-a'), {'a'});
    await store.forget('a', 'hotel-a');
    expect(await store.deletedIds(hotelId: 'hotel-a'), isEmpty);
  });

  test('v15 migration preserves existing rows and adds deletion markers',
      () async {
    final db = AppDatabase(NativeDatabase.memory(setup: (raw) {
      raw.execute('CREATE TABLE bookings (id TEXT PRIMARY KEY, hotel_id TEXT)');
      raw.execute("INSERT INTO bookings VALUES ('existing', 'hotel-a')");
      raw.execute('PRAGMA user_version = 15');
    }));
    addTearDown(db.close);
    expect(
        (await db.customSelect('SELECT id FROM bookings').get())
            .single
            .read<String>('id'),
        'existing');
    expect(await BookingDeletionStore(db).deletedIds(), isEmpty);
    expect(
        (await db.customSelect('PRAGMA user_version').get())
            .single
            .read<int>('user_version'),
        17);
  });

  test('large deletion histories are sent in bounded batches', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.batch((batch) {
      batch.insertAll(db.bookingDeletions, [
        for (var i = 0; i < 205; i++)
          BookingDeletionsCompanion.insert(
            bookingId: 'deleted-$i',
            hotelId: 'hotel-a',
          ),
      ]);
    });
    final batches = <List<String>>[];
    await BookingDeletionStore(db).applyRemoteDeletions('hotel-a',
        deleteRemote: (ids) async => batches.add(ids));
    expect(batches.map((b) => b.length), [100, 100, 5]);
    expect(batches.expand((b) => b).toSet().length, 205);
  });
}
