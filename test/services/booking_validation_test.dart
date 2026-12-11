import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/data/database.dart';
import 'package:roompilot_flutter/services/boutiflow_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late BoutiFlowService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
    service = BoutiFlowService(db);

    await db.into(db.hotels).insert(
          HotelsCompanion.insert(id: 'hotel_1', name: 'Bouti Hotel'),
        );
    await db.into(db.rooms).insert(
          RoomsCompanion.insert(
            id: 'room_1',
            hotelId: 'hotel_1',
            name: 'Oda 1',
          ),
        );
    await db.into(db.rooms).insert(
          RoomsCompanion.insert(
            id: 'room_2',
            hotelId: 'hotel_1',
            name: 'Oda 2',
          ),
        );
    await db.into(db.guests).insert(
          GuestsCompanion.insert(
            id: 'guest_1',
            hotelId: 'hotel_1',
            name: 'Zeynep',
            phone: const Value('05551112233'),
            identityNo: const Value('A123'),
          ),
        );
    await db.into(db.guests).insert(
          GuestsCompanion.insert(
            id: 'guest_2',
            hotelId: 'hotel_1',
            name: 'Umut',
          ),
        );
    await db.into(db.bookings).insert(
          BookingsCompanion.insert(
            id: 'booking_1',
            hotelId: 'hotel_1',
            roomId: 'room_1',
            guestId: 'guest_1',
            checkIn: DateTime(2026, 5, 14),
            checkOut: DateTime(2026, 5, 17),
          ),
        );
  });

  tearDown(() async {
    await db.close();
  });

  test('blocks overlapping bookings for the same room', () async {
    expect(
      service.createBooking(
        hotelId: 'hotel_1',
        roomId: 'room_1',
        guestId: 'guest_2',
        checkIn: DateTime(2026, 5, 16),
        checkOut: DateTime(2026, 5, 18),
      ),
      throwsA(
        isA<BookingValidationException>().having(
          (error) => error.type,
          'type',
          BookingValidationErrorType.roomConflict,
        ),
      ),
    );
  });

  test('import preflight blocks room conflicts before creating a guest',
      () async {
    expect(
      service.validateBookingCandidate(
        hotelId: 'hotel_1',
        roomId: 'room_1',
        guestId: 'ical_guest_not_saved_yet',
        checkIn: DateTime(2026, 5, 16),
        checkOut: DateTime(2026, 5, 18),
        status: 'reserved',
      ),
      throwsA(
        isA<BookingValidationException>().having(
          (error) => error.type,
          'type',
          BookingValidationErrorType.roomConflict,
        ),
      ),
    );
  });

  test('allows same-room check-in on the previous booking checkout day',
      () async {
    await service.createBooking(
      hotelId: 'hotel_1',
      roomId: 'room_1',
      guestId: 'guest_2',
      checkIn: DateTime(2026, 5, 17),
      checkOut: DateTime(2026, 5, 20),
    );

    final bookings = await service.fetchBookings('hotel_1');
    expect(bookings, hasLength(2));
  });

  test('ignores cancelled bookings while checking room conflicts', () async {
    await (db.update(db.bookings)
          ..where((booking) => booking.id.equals('booking_1')))
        .write(const BookingsCompanion(status: Value('cancelled')));

    await service.createBooking(
      hotelId: 'hotel_1',
      roomId: 'room_1',
      guestId: 'guest_2',
      checkIn: DateTime(2026, 5, 15),
      checkOut: DateTime(2026, 5, 16),
    );

    final bookings = await service.fetchBookings('hotel_1');
    expect(bookings, hasLength(1));
  });

  test('blocks the same guest from overlapping stays in different rooms',
      () async {
    expect(
      service.createBooking(
        hotelId: 'hotel_1',
        roomId: 'room_2',
        guestId: 'guest_1',
        checkIn: DateTime(2026, 5, 15),
        checkOut: DateTime(2026, 5, 16),
      ),
      throwsA(
        isA<BookingValidationException>().having(
          (error) => error.type,
          'type',
          BookingValidationErrorType.guestConflict,
        ),
      ),
    );
  });

  test('blocks overlapping stays for guests sharing phone or identity',
      () async {
    await db.into(db.guests).insert(
          GuestsCompanion.insert(
            id: 'guest_same_phone',
            hotelId: 'hotel_1',
            name: 'Ayse',
            phone: const Value('05551112233'),
          ),
        );
    await db.into(db.guests).insert(
          GuestsCompanion.insert(
            id: 'guest_same_identity',
            hotelId: 'hotel_1',
            name: 'Mehmet',
            identityNo: const Value('A123'),
          ),
        );

    expect(
      service.createBooking(
        hotelId: 'hotel_1',
        roomId: 'room_2',
        guestId: 'guest_same_phone',
        checkIn: DateTime(2026, 5, 15),
        checkOut: DateTime(2026, 5, 16),
      ),
      throwsA(
        isA<BookingValidationException>().having(
          (error) => error.type,
          'type',
          BookingValidationErrorType.guestConflict,
        ),
      ),
    );

    expect(
      service.createBooking(
        hotelId: 'hotel_1',
        roomId: 'room_2',
        guestId: 'guest_same_identity',
        checkIn: DateTime(2026, 5, 15),
        checkOut: DateTime(2026, 5, 16),
      ),
      throwsA(
        isA<BookingValidationException>().having(
          (error) => error.type,
          'type',
          BookingValidationErrorType.guestConflict,
        ),
      ),
    );
  });

  test('allows overlapping stays for guests with the same name only', () async {
    await db.into(db.guests).insert(
          GuestsCompanion.insert(
            id: 'guest_same_name',
            hotelId: 'hotel_1',
            name: 'Zeynep',
          ),
        );

    await service.createBooking(
      hotelId: 'hotel_1',
      roomId: 'room_2',
      guestId: 'guest_same_name',
      checkIn: DateTime(2026, 5, 15),
      checkOut: DateTime(2026, 5, 16),
    );

    final bookings = await service.fetchBookings('hotel_1');
    expect(bookings, hasLength(2));
  });

  test('ignores the current booking while validating updates', () async {
    final original =
        (await service.fetchBookings('hotel_1')).singleWhere((booking) {
      return booking.id == 'booking_1';
    });

    await service.updateBooking(original.copyWith(priceTotal: 3000));

    final updated =
        (await service.fetchBookings('hotel_1')).singleWhere((booking) {
      return booking.id == 'booking_1';
    });
    expect(updated.priceTotal, 3000);
  });

  test('blocks bookings with an invalid date range', () async {
    expect(
      service.createBooking(
        hotelId: 'hotel_1',
        roomId: 'room_2',
        guestId: 'guest_2',
        checkIn: DateTime(2026, 5, 20),
        checkOut: DateTime(2026, 5, 20),
      ),
      throwsA(
        isA<BookingValidationException>().having(
          (error) => error.type,
          'type',
          BookingValidationErrorType.invalidDateRange,
        ),
      ),
    );
  });

  test('wipeAllData clears all data tables and re-seeds default room type and message templates', () async {
    // Enable SQLite foreign key constraints specifically for this test
    await db.customStatement('PRAGMA foreign_keys = ON;');

    await service.createRoom('Temp Room', hotelId: 'hotel_1', roomTypeId: 'rt_standard');
    
    // Add child table data referencing existing database rows to verify foreign keys constraints deletion order
    await db.into(db.guestDocuments).insert(
          GuestDocumentsCompanion.insert(
            id: 'doc_1',
            guestId: 'guest_1',
            filePath: 'path/to/file',
          ),
        );
    await db.into(db.messagesLog).insert(
          MessagesLogCompanion.insert(
            id: 'msg_1',
            hotelId: 'hotel_1',
            guestId: const Value('guest_1'),
            templateCode: 'checkout_thanks',
            language: 'tr',
            renderedBody: 'Teşekkürler',
            channel: 'whatsapp',
          ),
        );
    await db.into(db.payments).insert(
          PaymentsCompanion.insert(
            id: 'pay_1',
            bookingId: 'booking_1',
            amount: 150.0,
            date: DateTime.now(),
          ),
        );
    await db.into(db.roomServiceOrders).insert(
          RoomServiceOrdersCompanion.insert(
            id: 'order_1',
            hotelId: 'hotel_1',
            roomId: 'room_1',
            itemName: 'Coffee',
            price: 5.0,
          ),
        );

    var rooms = await service.fetchRooms('hotel_1');
    expect(rooms, isNotEmpty);

    await service.wipeAllData('hotel_1');

    final bookings = await service.fetchBookings('hotel_1');
    expect(bookings, isEmpty);

    rooms = await service.fetchRooms('hotel_1');
    expect(rooms, isEmpty);

    final guests = await service.fetchGuests('hotel_1');
    expect(guests, isEmpty);

    final roomTypes = await service.fetchRoomTypes();
    expect(roomTypes, isNotEmpty);
    expect(roomTypes.any((t) => t.id == 'rt_standard'), isTrue);

    final templates = await db.select(db.messageTemplates).get();
    expect(templates, isNotEmpty);
  });

  test('Caravan persistence: room and booking creation with caravan metadata and fields', () async {
    // 1. Create a room as a caravan
    await service.createRoom(
      'Mavi Karavan',
      hotelId: 'hotel_1',
      roomTypeId: 'rt_standard',
      isCaravan: true,
      licensePlate: '34ABC123',
    );

    final rooms = await service.fetchRooms('hotel_1');
    final caravanRoom = rooms.firstWhere((r) => r.name == 'Mavi Karavan');
    expect(caravanRoom.isCaravan, isTrue);
    expect(caravanRoom.licensePlate, '34ABC123');

    // 2. Create a booking for that caravan with odometer and fuel fields
    final checkIn = DateTime(2026, 6, 1);
    final checkOut = DateTime(2026, 6, 5);

    await service.createBooking(
      hotelId: 'hotel_1',
      roomId: caravanRoom.id,
      guestId: 'guest_1',
      checkIn: checkIn,
      checkOut: checkOut,
      odometerStart: 12500.0,
      odometerEnd: 12850.0,
      fuelLevel: 'fuelFull',
      fuelLevelReturn: 'fuelHalf',
      depositAmount: 1500.0,
      deliveryLocation: 'Kadıköy',
      returnLocation: 'Sabiha Gökçen',
    );

    final bookings = await service.fetchBookings('hotel_1');
    final caravanBooking = bookings.firstWhere((b) => b.room.id == caravanRoom.id);
    expect(caravanBooking.odometerStart, 12500.0);
    expect(caravanBooking.odometerEnd, 12850.0);
    expect(caravanBooking.fuelLevel, 'fuelFull');
    expect(caravanBooking.fuelLevelReturn, 'fuelHalf');
    expect(caravanBooking.depositAmount, 1500.0);
    expect(caravanBooking.deliveryLocation, 'Kadıköy');
    expect(caravanBooking.returnLocation, 'Sabiha Gökçen');

    // 3. Update the booking and retrieve it
    final updatedBooking = caravanBooking.copyWith(
      odometerEnd: 12900.0,
      fuelLevelReturn: 'fuelQuarter',
    );
    await service.updateBooking(updatedBooking);

    final bookingsAfterUpdate = await service.fetchBookings('hotel_1');
    final retrievedBooking = bookingsAfterUpdate.firstWhere((b) => b.room.id == caravanRoom.id);
    expect(retrievedBooking.odometerEnd, 12900.0);
    expect(retrievedBooking.fuelLevelReturn, 'fuelQuarter');
  });
}
