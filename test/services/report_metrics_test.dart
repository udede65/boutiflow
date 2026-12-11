import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/data/database.dart';
import 'package:roompilot_flutter/features/finance/finance_calculations.dart';
import 'package:roompilot_flutter/features/reports/report_metrics.dart';
import 'package:roompilot_flutter/services/boutiflow_service.dart';
import 'package:roompilot_flutter/services/ical_import_service.dart';

void main() {
  late AppDatabase db;
  late BoutiFlowService service;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    service = BoutiFlowService(db);
    await db.into(db.hotels).insert(
          HotelsCompanion.insert(id: 'hotel_1', name: 'Bouti Hotel'),
        );
    for (final id in ['r1', 'r2']) {
      await db.into(db.rooms).insert(
            RoomsCompanion.insert(id: id, hotelId: 'hotel_1', name: id),
          );
    }
    for (final guest in [
      ('g1', 'Zeynep'),
      ('g2', 'Umut'),
      ('g3', 'Ayse'),
      ('g_block', 'Airbnb (Not available)'),
      ('g_ical', 'Reserved'),
    ]) {
      await db.into(db.guests).insert(
            GuestsCompanion.insert(id: guest.$1, hotelId: 'hotel_1', name: guest.$2),
          );
    }
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> addBooking(
    String id, {
    String room = 'r1',
    String guest = 'g1',
    required DateTime checkIn,
    required DateTime checkOut,
    double? price,
    String status = 'reserved',
    String source = 'direct',
    bool isHourly = false,
    DateTime? holdUntil,
  }) {
    return db.into(db.bookings).insert(
          BookingsCompanion.insert(
            id: id,
            hotelId: 'hotel_1',
            roomId: room,
            guestId: guest,
            checkIn: checkIn,
            checkOut: checkOut,
            priceTotal: Value(price),
            status: Value(status),
            source: Value(source),
            isHourly: Value(isHourly),
            holdUntil: Value(holdUntil),
          ),
        );
  }

  group('calendar helpers', () {
    test('night counts ignore time of day and DST', () {
      // Check-in 14:00, check-out 10:00: 4 nights, not 3 (old inDays bug).
      expect(
        occupiedStayDates(DateTime(2026, 10, 30, 14), DateTime(2026, 11, 3, 10)),
        hasLength(4),
      );
      // Across the EU DST change (2026-03-29) and US change (2026-03-08).
      expect(calendarDaysBetween(DateTime(2026, 3, 28), DateTime(2026, 3, 30)), 2);
      expect(calendarDaysBetween(DateTime(2026, 3, 7, 23), DateTime(2026, 3, 9, 1)), 2);
      expect(periodDates(DateTime(2026, 3, 1), DateTime(2026, 4, 1)), hasLength(31));
    });

    test('hourly stays occupy their day once', () {
      expect(
        occupiedStayDates(DateTime(2026, 11, 1, 10), DateTime(2026, 11, 1, 14),
            isHourly: true),
        [DateTime(2026, 11, 1)],
      );
    });

    test('fuel levels are normalized', () {
      expect(normalizeFuelLevel('fuelFull'), 'full');
      expect(normalizeFuelLevel('Half'), 'half');
      expect(normalizeFuelLevel('1/4'), 'quarter');
      expect(normalizeFuelLevel('fuelEmpty'), 'empty');
    });

    test('iCal block detection', () {
      expect(isCalendarBlockSummary('Airbnb (Not available)'), isTrue);
      expect(isCalendarBlockSummary('CLOSED - Not available'), isTrue);
      expect(isCalendarBlockSummary('Blocked'), isTrue);
      expect(isCalendarBlockSummary('Reserved'), isFalse);
      expect(
        isCalendarBlock(source: 'direct', priceTotal: null, guestName: 'Blocked'),
        isFalse,
      );
    });
  });

  test('occupancy series is night based, per distinct room and skips '
      'cancelled and expired holds', () async {
    final now = DateTime(2026, 11, 1, 12);
    // r1: nights of Nov 2 and Nov 3; check-out day Nov 4 is free.
    await addBooking('a', checkIn: DateTime(2026, 11, 2, 15), checkOut: DateTime(2026, 11, 4, 11), price: 200);
    // Duplicate row on the same room must not exceed one room.
    await addBooking('dup', guest: 'g2', checkIn: DateTime(2026, 11, 2), checkOut: DateTime(2026, 11, 3), price: 100);
    await addBooking('cancelled', room: 'r2', checkIn: DateTime(2026, 11, 5), checkOut: DateTime(2026, 11, 6), status: 'cancelled');
    await addBooking('expired_hold', room: 'r2', checkIn: DateTime(2026, 11, 6), checkOut: DateTime(2026, 11, 7), holdUntil: DateTime(2026, 11, 1, 10));
    await addBooking('active_hold', room: 'r2', checkIn: DateTime(2026, 11, 7), checkOut: DateTime(2026, 11, 8), holdUntil: DateTime(2026, 11, 2));
    await addBooking('hourly', room: 'r2', guest: 'g3', checkIn: DateTime(2026, 11, 1, 10), checkOut: DateTime(2026, 11, 1, 14), isHourly: true, price: 50);

    final report = await service.fetchReports(
      'hotel_1',
      range: FinanceDateRange(start: DateTime(2026, 11, 1), endExclusive: DateTime(2026, 11, 8)),
      now: now,
    );

    expect(report.occupancySeries, [50.0, 50.0, 50.0, 0.0, 0.0, 0.0, 50.0]);
    expect(report.occupancySeries.every((v) => v <= 100), isTrue);
  });

  test('ADR/ALOS/RevPAR use calendar nights, pro-rate revenue and skip '
      'unpriced bookings and iCal blocks', () async {
    final now = DateTime(2026, 11, 1);
    // 4 nights (Oct 30 - Nov 2), only 2 inside November: 200 of 400.
    await addBooking('p1', checkIn: DateTime(2026, 10, 30, 14), checkOut: DateTime(2026, 11, 3, 10), price: 400, source: 'booking_com');
    await addBooking('p2', room: 'r2', guest: 'g2', checkIn: DateTime(2026, 11, 10, 15), checkOut: DateTime(2026, 11, 12, 11), price: 300);
    // iCal reservation without a price: counts as a booking, not in ADR.
    await addBooking('unpriced', guest: 'g_ical', checkIn: DateTime(2026, 11, 20), checkOut: DateTime(2026, 11, 25), source: 'airbnb');
    // iCal "Not available" block: occupancy only.
    await addBooking('block', room: 'r2', guest: 'g_block', checkIn: DateTime(2026, 11, 20), checkOut: DateTime(2026, 11, 22), source: 'airbnb');
    await addBooking('cancelled', room: 'r2', guest: 'g3', checkIn: DateTime(2026, 11, 25), checkOut: DateTime(2026, 11, 27), price: 999, status: 'cancelled');

    final report = await service.fetchReports(
      'hotel_1',
      range: FinanceDateRange(start: DateTime(2026, 11, 1), endExclusive: DateTime(2026, 12, 1)),
      now: now,
    );

    expect(report.adr, closeTo(125.0, 0.001)); // (200 + 300) / 4 nights
    expect(report.revPar, closeTo(500.0 / (2 * 30), 0.001));
    expect(report.totalRevenue, closeTo(500.0, 0.001));
    expect(report.averageLengthOfStay, closeTo(3.5, 0.001)); // (2 + 5) / 2
    // Cancelled bookings and blocks are not counted (PDF uses this value).
    expect(report.totalBookings, 2);
    expect(report.bookingSources, {'direct': 1, 'airbnb': 1});
    expect(report.channelRevenue['booking_com'], closeTo(200, 0.001));
    expect(report.channelRevenue['direct'], closeTo(300, 0.001));
    expect(report.topGuests.map((g) => g.name), isNot(contains('Airbnb (Not available)')));
  });

  test('repeat guest ratio only considers guests staying in the period', () async {
    final now = DateTime(2026, 11, 1);
    await addBooking('g1_old', checkIn: DateTime(2026, 9, 1), checkOut: DateTime(2026, 9, 3), price: 100, status: 'checkedOut');
    await addBooking('g1_new', checkIn: DateTime(2026, 11, 5), checkOut: DateTime(2026, 11, 6), price: 100);
    await addBooking('g2_new', room: 'r2', guest: 'g2', checkIn: DateTime(2026, 11, 5), checkOut: DateTime(2026, 11, 6), price: 100);
    // Guest with only an old stay is outside the period.
    await addBooking('g3_old', room: 'r2', guest: 'g3', checkIn: DateTime(2026, 8, 1), checkOut: DateTime(2026, 8, 2), price: 100, status: 'checkedOut');

    final report = await service.fetchReports(
      'hotel_1',
      range: FinanceDateRange(start: DateTime(2026, 11, 1), endExclusive: DateTime(2026, 12, 1)),
      now: now,
    );

    expect(report.repeatGuestRatio, 50.0);
  });

  test('dashboard occupancy ignores expired holds and counts rooms once', () async {
    final now = DateTime.now();
    await addBooking('active', checkIn: now.subtract(const Duration(days: 1)), checkOut: now.add(const Duration(days: 1)), price: 100, status: 'checkedIn');
    await addBooking('dup', guest: 'g2', checkIn: now.subtract(const Duration(days: 1)), checkOut: now.add(const Duration(days: 1)), price: 100, status: 'checkedIn');
    await addBooking('expired_hold', room: 'r2', guest: 'g3', checkIn: now.subtract(const Duration(days: 1)), checkOut: now.add(const Duration(days: 1)), holdUntil: now.subtract(const Duration(hours: 1)));

    final dashboard = await service.fetchDashboard('hotel_1');

    expect(dashboard.occupancy, 50.0);
  });
}
