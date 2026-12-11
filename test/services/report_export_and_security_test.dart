import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/core/models/entities.dart';
import 'package:roompilot_flutter/data/database.dart' as db_lib;
import 'package:roompilot_flutter/features/finance/finance_calculations.dart';
import 'package:roompilot_flutter/features/reports/report_metrics.dart';
import 'package:roompilot_flutter/services/boutiflow_service.dart';
import 'package:roompilot_flutter/services/pdf_service.dart';

Booking _booking(
  String id, {
  double price = 100,
  DateTime? holdUntil,
  BookingStatus status = BookingStatus.reserved,
}) {
  return Booking(
    id: id,
    room: const Room(id: 'r1', name: '101', capacity: 2, status: RoomStatus.clean),
    guest: Guest(id: 'g_$id', name: 'Guest $id', languageCode: 'en'),
    checkIn: DateTime(2026, 11, 10),
    checkOut: DateTime(2026, 11, 12),
    priceTotal: price,
    status: status,
    holdUntil: holdUntil,
  );
}

void main() {
  group('outstanding payments', () {
    test('expired holds are not listed as owed', () {
      final now = DateTime(2026, 11, 5, 12);
      final due = outstandingBookingBalances(
        [
          _booking('normal'),
          _booking('expired', holdUntil: DateTime(2026, 11, 5, 11)),
          _booking('active', holdUntil: DateTime(2026, 11, 6)),
          _booking('cancelled', status: BookingStatus.cancelled),
          _booking('paid'),
        ],
        [
          Payment(id: 'p', bookingId: 'paid', amount: 100, date: DateTime(2026, 11, 1), method: 'cash', type: 'payment'),
        ],
        now: now,
      );

      expect(due.map((e) => e.booking.id), ['normal', 'active']);
      expect(due.first.amount, 100);
    });
  });

  group('finance breakdown', () {
    test('booking + room service + other manual income add up to total', () {
      final totals = calculateFinanceTotals(
        payments: [
          Payment(id: 'p', bookingId: 'b', amount: 1000, date: DateTime(2026, 5, 10), method: 'cash', type: 'payment'),
        ],
        manualIncome: [
          Expense(id: 'i1', description: 'Room service', amount: 300, date: DateTime(2026, 5, 11), category: incomeCategoryCode('service')),
          Expense(id: 'i2', description: 'Minibar', amount: 250, date: DateTime(2026, 5, 11), category: incomeCategoryCode('food')),
        ],
        expenses: const [],
      );

      expect(totals.otherManualIncome, 250);
      expect(
        totals.bookingIncome + totals.roomServiceIncome + totals.otherManualIncome,
        totals.totalIncome,
      );
    });
  });

  group('CSV export', () {
    test('fields are escaped per RFC 4180', () {
      expect(csvField('plain'), 'plain');
      expect(csvField('Smith, John'), '"Smith, John"');
      expect(csvField('The "Suite"'), '"The ""Suite"""');
      expect(csvField('line1\nline2'), '"line1\nline2"');
      expect(csvField(null), '');
      expect(csvField(12.5), '12.5');
      expect(csvRow(['a,b', 'c', 3]), '"a,b",c,3');
    });
  });

  group('invoice', () {
    test('Turkish KDV breakdown only for TRY businesses', () {
      final tr = InvoiceTaxSummary.calculate(accommodationTotal: 1100, roomServiceTotal: 120, currency: 'TRY');
      expect(tr.showTurkishVat, isTrue);
      expect(tr.accommodationVat, closeTo(100, 0.001));
      expect(tr.roomServiceVat, closeTo(20, 0.001));
      expect(tr.totalBase, closeTo(1100, 0.001));
      expect(tr.grandTotal, 1220);

      final eur = InvoiceTaxSummary.calculate(accommodationTotal: 1100, roomServiceTotal: 120, currency: 'EUR');
      expect(eur.showTurkishVat, isFalse);
      expect(eur.totalVat, 0);
      expect(eur.grandTotal, 1220);
    });

    test('placeholder and relay emails are never printed', () {
      expect(printableHotelEmail('social_abc@boutiflow.local'), isNull);
      expect(printableHotelEmail('x1y2@privaterelay.appleid.com'), isNull);
      expect(printableHotelEmail('hotel@example.com'), isNull);
      expect(printableHotelEmail(''), isNull);
      expect(printableHotelEmail('info@pension.com'), 'info@pension.com');
    });
  });

  group('password storage', () {
    late db_lib.AppDatabase db;
    late BoutiFlowService service;

    setUp(() {
      db = db_lib.AppDatabase(NativeDatabase.memory());
      service = BoutiFlowService(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('registerUser stores a salted hash and login verifies it', () async {
      await service.registerUser(
        email: 'owner@pension.com',
        password: 'secret-123',
        hotelName: 'Pension',
        languageCode: 'en',
      );

      final row = await db.select(db.users).getSingle();
      expect(row.passwordHash, startsWith(r'sha256$'));
      expect(row.passwordHash, isNot(contains('secret-123')));
      expect(row.passwordHash.split(r'$'), hasLength(3));

      expect(await service.loginUser('owner@pension.com', 'secret-123'), isNotNull);
      expect(await service.loginUser('owner@pension.com', 'wrong'), isNull);
      expect(await service.loginUser('owner@pension.com', row.passwordHash), isNull);
    });

    test('same password gets different salts', () {
      final a = BoutiFlowService.hashPassword('pw');
      final b = BoutiFlowService.hashPassword('pw');
      expect(a, isNot(b));
      expect(BoutiFlowService.verifyPasswordHash('pw', a), isTrue);
      expect(BoutiFlowService.verifyPasswordHash('pw', b), isTrue);
      expect(BoutiFlowService.verifyPasswordHash('nope', a), isFalse);
    });

    test('legacy plain-text rows are accepted once and upgraded', () async {
      await db.into(db.hotels).insert(db_lib.HotelsCompanion.insert(id: 'h1', name: 'Legacy'));
      await db.into(db.users).insert(db_lib.UsersCompanion.insert(
            id: 'u1',
            email: 'legacy@pension.com',
            passwordHash: 'plain-pw',
            hotelId: const Value('h1'),
          ));

      expect(await service.loginUser('legacy@pension.com', 'wrong'), isNull);
      expect(await service.loginUser('legacy@pension.com', 'plain-pw'), isNotNull);

      final row = await db.select(db.users).getSingle();
      expect(row.passwordHash, startsWith(r'sha256$'));
      expect(BoutiFlowService.verifyPasswordHash('plain-pw', row.passwordHash), isTrue);
      expect(await service.loginUser('legacy@pension.com', 'plain-pw'), isNotNull);
    });

    test('social login placeholder is not a usable password', () async {
      await db.into(db.hotels).insert(db_lib.HotelsCompanion.insert(id: 'h1', name: 'Social'));
      await db.into(db.users).insert(db_lib.UsersCompanion.insert(
            id: 'u1',
            email: 'social@pension.com',
            passwordHash: 'social_login',
            hotelId: const Value('h1'),
          ));

      expect(await service.loginUser('social@pension.com', 'social_login'), isNull);
    });
  });
}
