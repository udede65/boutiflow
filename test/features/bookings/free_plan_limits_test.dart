import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:roompilot_flutter/core/localization/app_localizations.dart';
import 'package:roompilot_flutter/core/models/entities.dart';
import 'package:roompilot_flutter/core/services/plan_limits.dart';
import 'package:roompilot_flutter/core/widgets/free_plan_usage_card.dart';
import 'package:roompilot_flutter/features/bookings/new_booking_gate.dart';
import 'package:roompilot_flutter/features/bookings/services/invoice_contact.dart';
import 'package:roompilot_flutter/features/paywall/paywall_triggers.dart';
import 'package:roompilot_flutter/providers/booking_providers.dart';
import 'package:roompilot_flutter/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _room = Room(id: 'r1', name: 'Room 1', capacity: 2, status: RoomStatus.clean);
const _guest = Guest(id: 'g1', name: 'Ana', languageCode: 'en');

List<Booking> _bookings(int count) => List.generate(
      count,
      (i) => Booking(
        id: 'b$i',
        room: _room,
        guest: _guest,
        checkIn: DateTime(2027, 1, 1 + i * 2),
        checkOut: DateTime(2027, 1, 2 + i * 2),
        status: BookingStatus.reserved,
        paymentStatus: PaymentStatus.unpaid,
        source: 'direct',
      ),
    );

class _Account extends AppStateNotifier {
  _Account(this.plan);
  final PlanType plan;

  @override
  AppState build() => AppState(
        isAuthenticated: true,
        selectedLocale: 'en',
        user: UserProfile(
          hotelId: 'h1',
          email: 'owner@hotel.test',
          displayName: 'Owner',
          hotelName: 'Hotel',
          languageCode: 'en',
          plan: plan,
        ),
      );
}

Widget _app({required PlanType plan, required int bookings, int rooms = 1}) {
  final router = GoRouter(routes: [
    GoRoute(
      path: '/',
      builder: (context, _) => Scaffold(
        body: Consumer(
          builder: (context, ref, _) => Column(children: [
            const FreePlanUsageCard(),
            TextButton(
              onPressed: () => openNewBookingForm(context, ref),
              child: const Text('new booking'),
            ),
          ]),
        ),
      ),
    ),
    GoRoute(
      path: '/bookings/add',
      builder: (_, __) => const Scaffold(body: Text('BOOKING FORM')),
    ),
    GoRoute(
      path: '/paywall',
      builder: (_, __) => const Scaffold(body: Text('PAYWALL')),
    ),
  ]);
  return ProviderScope(
    overrides: [
      appStateProvider.overrideWith(() => _Account(plan)),
      bookingsProvider.overrideWith((ref) => _bookings(bookings)),
      roomsProvider.overrideWith((ref) => List.filled(rooms, _room)),
    ],
    child: MaterialApp.router(
      routerConfig: router,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    ),
  );
}

void main() {
  group('plan limits', () {
    test('free plan allows unlimited bookings and 2 rooms', () {
      expect(canStartNewBooking(PlanType.free, 6), isTrue);
      expect(canStartNewBooking(PlanType.free, 7), isTrue);
      expect(canStartNewBooking(PlanType.free, 5000), isTrue);
      expect(canStartNewRoom(PlanType.free, 1), isTrue);
      expect(canStartNewRoom(PlanType.free, 2), isFalse);
      expect(canStartNewBooking(PlanType.premium, 500), isTrue);
      expect(canStartNewRoom(PlanType.premiumPlus, 500), isTrue);
    });

    test('remaining counters never go negative', () {
      expect(PlanLimits.remainingBookings(PlanType.free, 12),
          greaterThan(1000));
      expect(PlanLimits.remainingRooms(PlanType.free, 1), 1);
      expect(PlanLimits.remainingRooms(PlanType.free, 3), 0);
    });

    test('usage label shows only rooms left while bookings are unlimited', () {
      final label =
          freePlanUsageLabel(AppLocalizations(const Locale('en')), PlanType.free, 5, 1);
      expect(label, '1 of 2 rooms left');
    });

    test('free plan can open the month calendar view', () {
      expect(PlanLimits.canUseCalendarRange(PlanType.free, 30), isTrue);
      expect(PlanLimits.canUseCalendarRange(PlanType.free, 90), isFalse);
    });

    test('housekeeping add room enforces the room limit', () {
      final source =
          File('lib/features/housekeeping/housekeeping_page.dart').readAsStringSync();
      expect(source, contains('canStartNewRoom('));
      expect(source, contains('showRoomLimitReached('));
    });
  });

  group('new booking gate', () {
    testWidgets('opens the form while the free plan has bookings left',
        (tester) async {
      await tester.pumpWidget(_app(plan: PlanType.free, bookings: 6));
      await tester.pumpAndSettle();
      expect(find.text('Free plan: 1 of 2 rooms left'), findsOneWidget);
      await tester.tap(find.text('new booking'));
      await tester.pumpAndSettle();
      expect(find.text('BOOKING FORM'), findsOneWidget);
    });

    testWidgets('free plan keeps opening the form after many bookings',
        (tester) async {
      await tester.pumpWidget(_app(plan: PlanType.free, bookings: 40));
      await tester.pumpAndSettle();
      await tester.tap(find.text('new booking'));
      await tester.pumpAndSettle();
      expect(find.text('BOOKING FORM'), findsOneWidget);
      expect(find.text('PAYWALL'), findsNothing);
    });

    testWidgets('premium users skip the limit and the usage card',
        (tester) async {
      await tester.pumpWidget(_app(plan: PlanType.premium, bookings: 40));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('freePlanUsageCard')), findsNothing);
      await tester.tap(find.text('new booking'));
      await tester.pumpAndSettle();
      expect(find.text('BOOKING FORM'), findsOneWidget);
    });
  });

  group('first booking paywall', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('is offered exactly once to free users after their first booking',
        () async {
      expect(
          await PaywallTriggers.consumeFirstBookingPaywall(
              isPremium: false, isFirstBooking: true),
          isTrue);
      expect(
          await PaywallTriggers.consumeFirstBookingPaywall(
              isPremium: false, isFirstBooking: true),
          isFalse);
    });

    test('is never offered to premium users or for later bookings', () async {
      expect(
          await PaywallTriggers.consumeFirstBookingPaywall(
              isPremium: true, isFirstBooking: true),
          isFalse);
      expect(
          await PaywallTriggers.consumeFirstBookingPaywall(
              isPremium: false, isFirstBooking: false),
          isFalse);
    });
  });

  test('invoice email never uses placeholder addresses', () {
    expect(invoiceContactEmail(['social_abc@boutiflow.local', null]), '');
    expect(invoiceContactEmail(['hotel@example.com']), '');
    expect(
        invoiceContactEmail(['social_x@boutiflow.local', 'stay@pension.de']),
        'stay@pension.de');
    expect(invoiceContactEmail([' info@guesthouse.com ']), 'info@guesthouse.com');
  });
}
