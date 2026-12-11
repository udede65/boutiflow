import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/core/models/entities.dart';
import 'package:roompilot_flutter/core/localization/app_localizations.dart';
import 'package:roompilot_flutter/features/finance/finance_calculations.dart';
import 'package:roompilot_flutter/services/pdf_service.dart';

import 'package:intl/date_symbol_data_local.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('en', null);
    // Mock the printing MethodChannel to prevent native method call errors during headless tests
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('net.nfet.printing'),
      (MethodCall methodCall) async {
        return 1; // Success code
      },
    );
  });

  group('PDF currency formatting', () {
    test(
        'uses TL text for Turkish lira because PDF fonts may not render the symbol',
        () {
      expect(formatPdfAmount(3000, '₺'), '3000 TL');
      expect(formatPdfAmount(3000.5, '₺', decimalDigits: 2), '3000.50 TL');
    });

    test('keeps supported currency symbols unchanged', () {
      expect(formatPdfAmount(3000, '€'), '3000 €');
      expect(formatPdfAmount(3000, r'$'), r'3000 $');
    });
  });

  group('Invoice and Report PDF Generation', () {
    test('generateInvoice produces PDF without throwing errors', () async {
      final pdfService = PdfService();

      final room = Room(
        id: 'r1',
        name: 'Room 101',
        capacity: 2,
        status: RoomStatus.clean,
        isCaravan: true,
        licensePlate: '34ABC123',
      );

      final guest = Guest(
        id: 'g1',
        name: 'John Doe',
        languageCode: 'en',
        email: 'john@example.com',
        phone: '12345678',
        visitCount: 1,
        totalSpent: 0,
      );

      final booking = Booking(
        id: 'b1',
        room: room,
        guest: guest,
        checkIn: DateTime.now(),
        checkOut: DateTime.now().add(const Duration(days: 2)),
        priceTotal: 200,
        odometerStart: 1000,
        odometerEnd: 1250,
        fuelLevel: 'Full',
        fuelLevelReturn: 'Half',
      );

      final hotel = UserProfile(
        hotelId: 'h1',
        email: 'hotel@example.com',
        displayName: 'Manager',
        hotelName: 'Bouti Hotel',
        languageCode: 'en',
        plan: PlanType.premium,
        currency: 'EUR',
      );

      final l10n = AppLocalizations(const Locale('en'));

      final orders = [
        RoomServiceOrder(
          id: 'ord1',
          hotelId: 'h1',
          roomId: 'r1',
          itemName: 'Pizza',
          quantity: 1,
          price: 15,
          status: RoomServiceStatus.delivered,
          createdAt: DateTime.now(),
        ),
      ];

      final payments = [
        Payment(
          id: 'p1',
          bookingId: 'b1',
          amount: 215,
          date: DateTime.now(),
          method: 'cash',
          type: 'payment',
        ),
      ];

      // Verifying execution does not crash
      await expectLater(
        pdfService.generateInvoice(booking, hotel, l10n, orders, payments: payments),
        completes,
      );
    });

    test('generateReportPdf produces PDF without throwing errors', () async {
      final pdfService = PdfService();

      final report = ReportSummary(
        totalBookings: 5,
        totalRevenue: 1500.0,
        occupancySeries: [60.0, 70.0, 80.0, 50.0, 90.0, 100.0, 85.0],
        topGuests: [
          Guest(
            id: 'g1',
            name: 'John Doe',
            languageCode: 'en',
            visitCount: 3,
            totalSpent: 900.0,
          ),
        ],
        monthlyRevenue: {},
        bookingSources: {'airbnb': 2, 'booking_com': 3},
        revenueByRoomType: {'Standard': 1000.0, 'Suite': 500.0},
        averageLengthOfStay: 3.2,
        adr: 150.0,
        revPar: 120.0,
        repeatGuestRatio: 20.0,
        channelRevenue: {'airbnb': 600.0, 'booking_com': 900.0},
        roomServiceTotal: 120.0,
        topSellingItems: {'Pizza': 5, 'Cola': 8},
        housekeepingStatusCounts: {'clean': 10, 'dirty': 2, 'maintenance': 1},
        messagesSentCount: 25,
        distanceTraveledTotal: 750.0,
        fuelLevelReturnDistribution: {'Full': 2, 'Half': 1},
      );

      final hotel = UserProfile(
        hotelId: 'h1',
        email: 'hotel@example.com',
        displayName: 'Manager',
        hotelName: 'Bouti Hotel',
        languageCode: 'en',
        plan: PlanType.premium,
        currency: 'EUR',
      );

      final l10n = AppLocalizations(const Locale('en'));

      final totals = FinanceTotals(
        bookingIncome: 1500.0,
        roomServiceIncome: 0.0,
        manualIncome: 0.0,
        totalIncome: 1500.0,
        totalExpenses: 700.0,
        netProfit: 800.0,
      );

      final range = FinanceDateRange(
        start: DateTime.now().subtract(const Duration(days: 30)),
        endExclusive: DateTime.now(),
      );

      final room = Room(
        id: 'r1',
        name: 'Room 101',
        capacity: 2,
        status: RoomStatus.clean,
        isCaravan: false,
      );

      final guest = Guest(
        id: 'g1',
        name: 'John Doe',
        languageCode: 'en',
        visitCount: 1,
        totalSpent: 0,
      );

      final booking = Booking(
        id: 'b1',
        room: room,
        guest: guest,
        checkIn: DateTime.now().add(const Duration(days: 5)),
        checkOut: DateTime.now().add(const Duration(days: 7)),
        priceTotal: 300.0,
      );

      await expectLater(
        pdfService.generateReportPdf(
          report,
          hotel,
          l10n,
          totals,
          range,
          expensesByCategory: const {'Supplies': 500.0, 'Utilities': 200.0},
          upcomingBookings: [booking],
        ),
        completes,
      );
    });
  });
}
