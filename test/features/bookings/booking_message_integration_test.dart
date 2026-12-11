import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';
import 'package:roompilot_flutter/core/localization/app_localizations.dart';
import 'package:roompilot_flutter/core/models/entities.dart';
import 'package:roompilot_flutter/data/database.dart';
import 'package:roompilot_flutter/features/bookings/booking_form_screen.dart';
import 'package:roompilot_flutter/services/boutiflow_service.dart';
import 'package:roompilot_flutter/services/providers.dart';
import 'package:roompilot_flutter/state/app_state.dart';

class _State extends AppStateNotifier {
  @override
  AppState build() => const AppState(
      isAuthenticated: true,
      selectedLocale: 'tr',
      user: UserProfile(
          hotelId: 'h',
          email: 'test@example.com',
          displayName: 'Test',
          hotelName: 'Test',
          languageCode: 'tr',
          plan: PlanType.premium,
          currency: 'TRY'));
}

void main() {
  late AppDatabase db;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
    await db
        .into(db.hotels)
        .insert(HotelsCompanion.insert(id: 'h', name: 'Test'));
    await db
        .into(db.rooms)
        .insert(RoomsCompanion.insert(id: 'r', hotelId: 'h', name: 'Cabin'));
    await db
        .into(db.guests)
        .insert(GuestsCompanion.insert(id: 'g', hotelId: 'h', name: 'John'));
  });
  tearDown(() => db.close());
  Future<void> open(WidgetTester tester, {String guestName = 'John'}) async {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const Scaffold()),
      GoRoute(
          path: '/booking',
          builder: (_, __) => const BookingFormScreen(initialRoomId: 'r')),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
        overrides: [
          boutiFlowServiceProvider.overrideWithValue(BoutiFlowService(db)),
          appStateProvider.overrideWith(_State.new),
        ],
        child: MaterialApp.router(
            routerConfig: router,
            locale: const Locale('tr'),
            theme: ThemeData(
                useMaterial3: false, splashFactory: InkRipple.splashFactory),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizationsDelegate(),
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate
            ])));
    await tester.pumpAndSettle();
    router.push('/booking');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('prepareBookingMessage')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('bookingMessageInput')),
        '$guestName, 12–15 Temmuz 2027, toplam 450 TRY, kapora 100 TRY');
    await tester.tap(find.text('Önerilen alanları incele'));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'review and apply do not persist; normal Save creates one unpaid booking',
      (tester) async {
    await open(tester);
    expect(await db.select(db.bookings).get(), isEmpty);
    await tester.ensureVisible(find.byKey(const Key('applyBookingMessage')));
    await tester.tap(find.byKey(const Key('applyBookingMessage')));
    await tester.pumpAndSettle();
    expect(await db.select(db.bookings).get(), isEmpty);
    expect((await db.select(db.guests).get()).length, 1);
    // Normal form validation and Save still own all persistence.
    final save = find.text('REZERVASYON OLUŞTUR');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
        save, find.byType(ListView), const Offset(0, -400));
    await tester.tap(save);
    await tester.pumpAndSettle();
    final rows = await db.select(db.bookings).get();
    expect(rows.length, 1);
    expect(rows.single.guestId, 'g');
    expect(rows.single.roomId, 'r');
    expect(rows.single.checkIn, DateTime(2027, 7, 12));
    expect(rows.single.checkOut, DateTime(2027, 7, 15));
    expect(rows.single.priceTotal, 450);
    expect(rows.single.paymentStatus, 'unpaid');
    expect(await db.select(db.payments).get(), isEmpty);
  });
  testWidgets('cancel leaves guests and bookings untouched', (tester) async {
    await open(tester);
    await tester.ensureVisible(find.text('İptal'));
    await tester.tap(find.text('İptal'));
    await tester.pumpAndSettle();
    expect(await db.select(db.bookings).get(), isEmpty);
    expect((await db.select(db.guests).get()).length, 1);
    expect(find.byKey(const Key('prepareBookingMessage')), findsOneWidget);
  });
  testWidgets('unknown guest is only created after explicit guest Save',
      (tester) async {
    await open(tester, guestName: 'Alice');
    await tester.ensureVisible(find.byKey(const Key('applyBookingMessage')));
    await tester.tap(find.byKey(const Key('applyBookingMessage')));
    await tester.pumpAndSettle();
    expect((await db.select(db.guests).get()).length, 1);
    final l10n = AppLocalizations(const Locale('tr'));
    await tester.tap(find.text(l10n.t('addGuest')));
    await tester.pumpAndSettle();
    expect(
        find.byWidgetPredicate(
            (w) => w is TextField && w.controller?.text == 'Alice'),
        findsOneWidget);
    expect((await db.select(db.guests).get()).length, 1);
    await tester.tap(find.text(l10n.upper('save')));
    await tester.pumpAndSettle();
    final guests = await db.select(db.guests).get();
    expect(guests.length, 2);
    expect(guests.where((g) => g.name == 'Alice').length, 1);
    expect(await db.select(db.bookings).get(), isEmpty);
    final dropdown = tester.widget<DropdownButtonFormField<String>>(
        find.byType(DropdownButtonFormField<String>).first);
    expect(
        dropdown.initialValue, guests.singleWhere((g) => g.name == 'Alice').id);
  });
}
