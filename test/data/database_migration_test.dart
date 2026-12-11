import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/data/database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Database schema migration from version 14 to 17 adds caravan and booking deadline columns', () async {
    // Initialize a memory database simulating version 14
    final executor = NativeDatabase.memory(
      setup: (rawDb) {
        // Create rooms and bookings tables exactly as they were in version 14
        rawDb.execute('''
          CREATE TABLE rooms (
            id TEXT NOT NULL PRIMARY KEY,
            hotel_id TEXT NOT NULL,
            room_type_id TEXT,
            name TEXT NOT NULL,
            capacity INTEGER NOT NULL DEFAULT 2,
            status TEXT NOT NULL DEFAULT 'clean',
            sort_order INTEGER NOT NULL DEFAULT 0,
            updated_at INTEGER
          );
        ''');

        rawDb.execute('''
          CREATE TABLE bookings (
            id TEXT NOT NULL PRIMARY KEY,
            hotel_id TEXT NOT NULL,
            room_id TEXT NOT NULL,
            guest_id TEXT NOT NULL,
            check_in INTEGER NOT NULL,
            check_out INTEGER NOT NULL,
            status TEXT NOT NULL DEFAULT 'reserved',
            source TEXT NOT NULL DEFAULT 'direct',
            price_total REAL,
            payment_status TEXT NOT NULL DEFAULT 'unpaid',
            notes TEXT,
            is_hourly INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL,
            updated_at INTEGER
          );
        ''');

        // Set user_version to 14
        rawDb.execute('PRAGMA user_version = 14;');
      },
    );

    // Open AppDatabase. This triggers the schema migration (onUpgrade from 14 to 17)
    final db = AppDatabase(executor);

    // Trigger open
    await db.customSelect('SELECT 1').get();

    // Verify migration by checking if we can insert/select caravan fields successfully
    // (If columns were not created, inserting into them would throw an SQLite exception)
    
    // 1. Check user_version is now 17
    final versionResult = await db.customSelect('PRAGMA user_version;').getSingle();
    final currentVersion = versionResult.data['user_version'] as int;
    expect(currentVersion, 17);

    // 2. Try inserting a room with caravan columns
    await db.customStatement('''
      INSERT INTO rooms (id, hotel_id, name, is_caravan, license_plate)
      VALUES ('room_caravan_test', 'h_1', 'Test Caravan', 1, '34ABC999');
    ''');

    // 3. Try inserting a booking with caravan columns
    await db.customStatement('''
      INSERT INTO bookings (
        id, hotel_id, room_id, guest_id, check_in, check_out,
        odometer_start, odometer_end, fuel_level, fuel_level_return,
        deposit_amount, delivery_location, return_location, created_at
      )
      VALUES (
        'booking_caravan_test', 'h_1', 'room_caravan_test', 'g_1', 1770000000, 1770100000,
        1000.0, 1200.0, 'fuelFull', 'fuelHalf', 500.0, 'IST', 'SAW', 1770000000
      );
    ''');

    // 4. Retrieve values and verify
    final roomRow = await db.customSelect("SELECT * FROM rooms WHERE id = 'room_caravan_test';").getSingle();
    expect(roomRow.data['is_caravan'], 1);
    expect(roomRow.data['license_plate'], '34ABC999');

    final bookingRow = await db.customSelect("SELECT * FROM bookings WHERE id = 'booking_caravan_test';").getSingle();
    expect(bookingRow.data['odometer_start'], 1000.0);
    expect(bookingRow.data['odometer_end'], 1200.0);
    expect(bookingRow.data['fuel_level'], 'fuelFull');
    expect(bookingRow.data['fuel_level_return'], 'fuelHalf');
    expect(bookingRow.data['deposit_amount'], 500.0);
    expect(bookingRow.data['delivery_location'], 'IST');
    expect(bookingRow.data['return_location'], 'SAW');
    expect(bookingRow.data, containsPair('hold_until', null));
    expect(bookingRow.data, containsPair('payment_due_at', null));

    await db.close();
  });
}
