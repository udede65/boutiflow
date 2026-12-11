import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:roompilot_flutter/core/localization/app_localizations.dart';
import 'package:roompilot_flutter/core/models/entities.dart';
import 'package:roompilot_flutter/core/theme/neo_brutalist_theme.dart';
import 'package:roompilot_flutter/features/dashboard/today_tasks_page.dart';
import 'package:roompilot_flutter/features/finance/payments_page.dart';
import 'package:roompilot_flutter/providers/booking_providers.dart';

void main() {
  Future<void> open(WidgetTester tester,
      {List<Booking> bookings = const [],
      bool pushFromDashboard = true}) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final router = GoRouter(
      initialLocation: pushFromDashboard ? '/dashboard' : '/today-tasks',
      routes: [
        GoRoute(
          path: '/dashboard',
          builder: (_, __) => const Scaffold(body: Text('Dashboard')),
        ),
        GoRoute(
            path: '/today-tasks', builder: (_, __) => const TodayTasksPage()),
        GoRoute(
          path: '/bookings/:id',
          builder: (_, state) =>
              Scaffold(body: Text(state.pathParameters['id']!)),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        bookingsProvider.overrideWith((ref) => bookings),
        roomsProvider.overrideWith((ref) => const <Room>[]),
        paymentsProvider.overrideWith((ref) => const <Payment>[]),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: ThemeData.dark(),
        locale: const Locale('tr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizationsDelegate(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (_, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: 1.5,
          child: child!,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    if (pushFromDashboard) {
      router.push('/today-tasks');
      await tester.pumpAndSettle();
    }
  }

  testWidgets('uses the BoutiFlow palette for empty tasks under dark theme',
      (tester) async {
    await open(tester);
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        NeoBrutalistTheme.cream);
    expect(tester.widget<AppBar>(find.byType(AppBar)).foregroundColor,
        NeoBrutalistTheme.black);
    expect(find.byIcon(Icons.event_available_rounded), findsOneWidget);
    expect(find.text('Bugün için bekleyen iş yok.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final pushFromDashboard in [true, false]) {
    testWidgets(
        'visible back button returns to dashboard (push=$pushFromDashboard)',
        (tester) async {
      await open(tester, pushFromDashboard: pushFromDashboard);
      final back = find.byType(BackButton);
      expect(tester.widget<BackButton>(back).color, NeoBrutalistTheme.black);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.text('Dashboard'), findsOneWidget);
    });
  }

  testWidgets('a task with a long label and payment amount opens its booking',
      (tester) async {
    final now = DateTime.now();
    await open(tester, bookings: [
      Booking(
        id: 'test-booking',
        room: const Room(
            id: 'room',
            name: 'Göl manzaralı büyük bungalov',
            capacity: 2,
            status: RoomStatus.clean),
        guest: const Guest(id: 'guest', name: 'Deniz Kaya', languageCode: 'tr'),
        checkIn: now.subtract(const Duration(days: 1)),
        checkOut: now.add(const Duration(days: 1)),
        paymentDueAt: now,
        priceTotal: 1250,
      ),
    ]);

    final task = find.text('Kalan ödemeler');
    expect(task, findsOneWidget);
    expect(find.textContaining('Deniz Kaya'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(task);
    await tester.pumpAndSettle();
    expect(find.text('test-booking'), findsOneWidget);
  });
}
