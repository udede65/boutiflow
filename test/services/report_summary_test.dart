import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/data/database.dart';
import 'package:roompilot_flutter/features/finance/finance_calculations.dart';
import 'package:roompilot_flutter/services/boutiflow_service.dart';

void main() {
  late AppDatabase db;
  late BoutiFlowService service;
  // Fixed reference dates keep these tests independent of the current date.
  final may2026 = FinanceDateRange(
    start: DateTime(2026, 5, 1),
    endExclusive: DateTime(2026, 6, 1),
  );
  final nov2026 = FinanceDateRange(
    start: DateTime(2026, 11, 1),
    endExclusive: DateTime(2026, 12, 1),
  );
  final now = DateTime(2026, 11, 20, 12);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    service = BoutiFlowService(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('top guests are calculated from non-cancelled booking totals', () async {
    await db.into(db.hotels).insert(
          HotelsCompanion.insert(id: 'hotel_1', name: 'Bouti Hotel'),
        );
    await db.into(db.rooms).insert(
          RoomsCompanion.insert(
            id: 'room_1',
            hotelId: 'hotel_1',
            name: '101',
          ),
        );
    await db.into(db.guests).insert(
          GuestsCompanion.insert(
            id: 'guest_zeynep',
            hotelId: 'hotel_1',
            name: 'Zeynep',
            visitCount: const Value(0),
            totalSpent: const Value(0),
          ),
        );
    await db.into(db.guests).insert(
          GuestsCompanion.insert(
            id: 'guest_umut',
            hotelId: 'hotel_1',
            name: 'Umut',
            visitCount: const Value(0),
            totalSpent: const Value(0),
          ),
        );

    await db.into(db.bookings).insert(
          BookingsCompanion.insert(
            id: 'booking_1',
            hotelId: 'hotel_1',
            roomId: 'room_1',
            guestId: 'guest_zeynep',
            checkIn: DateTime(2026, 5, 10),
            checkOut: DateTime(2026, 5, 12),
            priceTotal: const Value(3000),
          ),
        );
    await db.into(db.payments).insert(
          PaymentsCompanion.insert(
            id: 'payment_1',
            bookingId: 'booking_1',
            amount: 3000.0,
            date: DateTime(2026, 5, 11),
            method: const Value('cash'),
            type: const Value('payment'),
          ),
        );
    await db.into(db.bookings).insert(
          BookingsCompanion.insert(
            id: 'booking_2',
            hotelId: 'hotel_1',
            roomId: 'room_1',
            guestId: 'guest_umut',
            checkIn: DateTime(2026, 5, 13),
            checkOut: DateTime(2026, 5, 14),
            priceTotal: const Value(1000),
            status: const Value('cancelled'),
          ),
        );

    final report = await service.fetchReports('hotel_1', range: may2026, now: now);

    expect(report.topGuests, hasLength(1));
    expect(report.topGuests.single.name, 'Zeynep');
    expect(report.topGuests.single.visitCount, 1);
    expect(report.topGuests.single.totalSpent, 3000);
    expect(report.revenueByRoomType, {unassignedRoomTypeReportKey: 3000});
  });

  test('new rooms without a selected type use the hotel default room type',
      () async {
    await db.into(db.hotels).insert(
          HotelsCompanion.insert(
            id: 'hotel_1',
            name: 'Bouti Hotel',
            defaultRoomPrice: const Value(1500),
          ),
        );
    await db.into(db.guests).insert(
          GuestsCompanion.insert(
            id: 'guest_1',
            hotelId: 'hotel_1',
            name: 'Zeynep',
          ),
        );

    await service.createRoom('Oda 1', hotelId: 'hotel_1', id: 'room_1');
    await db.into(db.bookings).insert(
          BookingsCompanion.insert(
            id: 'booking_1',
            hotelId: 'hotel_1',
            roomId: 'room_1',
            guestId: 'guest_1',
            checkIn: DateTime(2026, 5, 10),
            checkOut: DateTime(2026, 5, 12),
            priceTotal: const Value(3000),
          ),
        );
    await db.into(db.payments).insert(
          PaymentsCompanion.insert(
            id: 'payment_2',
            bookingId: 'booking_1',
            amount: 3000.0,
            date: DateTime(2026, 5, 11),
            method: const Value('cash'),
            type: const Value('payment'),
          ),
        );

    final report = await service.fetchReports('hotel_1', range: may2026, now: now);

    expect(report.revenueByRoomType, {'Standard': 3000});
  });

  test('fetchReports calculates detailed premium analytics', () async {
    await db.into(db.hotels).insert(
          HotelsCompanion.insert(id: 'hotel_1', name: 'Bouti Hotel', currency: const Value('EUR')),
        );

    await db.into(db.rooms).insert(RoomsCompanion.insert(id: 'room_clean_1', hotelId: 'hotel_1', name: '101', status: const Value('clean')));
    await db.into(db.rooms).insert(RoomsCompanion.insert(id: 'room_dirty_1', hotelId: 'hotel_1', name: '102', status: const Value('dirty')));
    await db.into(db.rooms).insert(RoomsCompanion.insert(id: 'room_maint_1', hotelId: 'hotel_1', name: '103', status: const Value('maintenance')));
    await db.into(db.rooms).insert(RoomsCompanion.insert(id: 'caravan_1', hotelId: 'hotel_1', name: 'Caravan A', isCaravan: const Value(true), licensePlate: const Value('34ABC123')));

    await db.into(db.guests).insert(GuestsCompanion.insert(id: 'guest_1', hotelId: 'hotel_1', name: 'Guest One', visitCount: const Value(2)));
    await db.into(db.guests).insert(GuestsCompanion.insert(id: 'guest_2', hotelId: 'hotel_1', name: 'Guest Two', visitCount: const Value(1)));

    // Earlier stay of guest_1 (before the period) makes them a repeat guest.
    await db.into(db.bookings).insert(
          BookingsCompanion.insert(
            id: 'b_0',
            hotelId: 'hotel_1',
            roomId: 'room_clean_1',
            guestId: 'guest_1',
            checkIn: DateTime(2026, 9, 1, 14),
            checkOut: DateTime(2026, 9, 3, 11),
            priceTotal: const Value(150.0),
            status: const Value('checkedOut'),
          ),
        );
    await db.into(db.bookings).insert(
          BookingsCompanion.insert(
            id: 'b_1',
            hotelId: 'hotel_1',
            roomId: 'room_clean_1',
            guestId: 'guest_1',
            checkIn: DateTime(2026, 11, 10, 14),
            checkOut: DateTime(2026, 11, 12, 11),
            priceTotal: const Value(200.0),
            source: const Value('booking_com'),
          ),
        );
    await db.into(db.bookings).insert(
          BookingsCompanion.insert(
            id: 'b_2',
            hotelId: 'hotel_1',
            roomId: 'caravan_1',
            guestId: 'guest_2',
            checkIn: DateTime(2026, 11, 11, 9),
            checkOut: DateTime(2026, 11, 14, 18),
            priceTotal: const Value(300.0),
            source: const Value('airbnb'),
            status: const Value('checkedOut'),
            odometerStart: const Value(1000.0),
            odometerEnd: const Value(1250.0),
            fuelLevel: const Value('fuelFull'),
            fuelLevelReturn: const Value('fuelHalf'),
          ),
        );

    await db.into(db.roomServiceOrders).insert(RoomServiceOrdersCompanion.insert(
        id: 'ord_1',
        hotelId: 'hotel_1',
        createdAt: Value(DateTime(2026, 11, 15)),
        roomId: 'room_clean_1',
        itemName: 'Pizza',
        quantity: const Value(2),
        price: 15.0,
        status: const Value('delivered'),
      ));
    await db.into(db.roomServiceOrders).insert(RoomServiceOrdersCompanion.insert(
        id: 'ord_2',
        hotelId: 'hotel_1',
        createdAt: Value(DateTime(2026, 11, 15)),
        roomId: 'room_clean_1',
        itemName: 'Cola',
        quantity: const Value(3),
        price: 4.0,
        status: const Value('delivered'),
      ));
    await db.into(db.roomServiceOrders).insert(RoomServiceOrdersCompanion.insert(
        id: 'ord_3',
        hotelId: 'hotel_1',
        createdAt: Value(DateTime(2026, 11, 15)),
        roomId: 'room_clean_1',
        itemName: 'Burger',
        quantity: const Value(1),
        price: 18.0,
        status: const Value('pending'),
      ));

    await db.into(db.messagesLog).insert(
          MessagesLogCompanion.insert(
            id: 'msg_1',
            hotelId: 'hotel_1',
            templateCode: 'checkout_thanks',
            language: 'tr',
            renderedBody: 'Teşekkürler',
            channel: 'whatsapp_copy',
            createdAt: Value(DateTime(2026, 11, 15)),
          ),
        );

    final report = await service.fetchReports('hotel_1', range: nov2026, now: now);

    expect(report.housekeepingStatusCounts['clean'], 2);
    expect(report.housekeepingStatusCounts['dirty'], 1);
    expect(report.housekeepingStatusCounts['maintenance'], 1);

    expect(report.roomServiceTotal, 42.0);
    expect(report.topSellingItems['Pizza'], 2);
    expect(report.topSellingItems['Cola'], 3);

    expect(report.messagesSentCount, 1);

    expect(report.repeatGuestRatio, 50.0);

    expect(report.averageLengthOfStay, 2.5);
    expect(report.adr, 100.0);
    expect(report.revPar, closeTo(500.0 / (4 * 30), 0.01));
    expect(report.totalBookings, 2);

    expect(report.distanceTraveledTotal, 250.0);
    // Legacy 'fuelHalf' values are normalized for the distribution.
    expect(report.fuelLevelReturnDistribution, {'half': 1});
  });
}
