import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/core/localization/app_localizations.dart';
import 'package:roompilot_flutter/core/theme/neo_brutalist_theme.dart';
import 'package:roompilot_flutter/core/models/entities.dart';
import 'package:roompilot_flutter/features/calendar/calendar_page.dart';
import 'package:roompilot_flutter/providers/booking_providers.dart';
import 'package:roompilot_flutter/services/ical_import_service.dart';
import 'package:roompilot_flutter/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('room menu exposes availability and saved iCal refresh status', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const room = Room(
        id: 'cab', name: 'Pine Cabin', capacity: 2, status: RoomStatus.clean);
    await IcalImportService().saveRefresh(
      room.id,
      'https://example.com/calendar.ics',
      DateTime(2026, 11, 8, 10, 15),
      2,
    );
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appStateProvider.overrideWith(_PremiumAccount.new),
          roomsProvider.overrideWith((ref) => [room]),
          bookingsProvider.overrideWith((ref) => const <Booking>[]),
        ],
        child: MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const CalendarPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'calendar grid');
    await tester.tap(find.text(room.name));
    await tester.pumpAndSettle();

    expect(find.text('Refresh linked calendar'), findsOneWidget);
    expect(find.textContaining('Last refreshed'), findsOneWidget);
    expect(find.textContaining('Conflicts: 2'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'room menu');
    await tester.tap(find.text('Share availability'));
    await tester.pumpAndSettle();
    expect(find.text('Select check-in and check-out dates'), findsOneWidget);
    final header = tester.widget<AppBar>(find.byType(AppBar).last);
    expect(header.backgroundColor, NeoBrutalistTheme.yellow);
    expect(header.iconTheme?.color, NeoBrutalistTheme.black);
    expect(tester.takeException(), isNull);
  });
}

class _PremiumAccount extends AppStateNotifier {
  @override
  AppState build() => const AppState(
        isAuthenticated: true,
        user: UserProfile(
          hotelId: 'test',
          email: 'test@example.com',
          displayName: 'Test',
          hotelName: 'Cabins',
          languageCode: 'en',
          plan: PlanType.premium,
          currency: 'EUR',
        ),
      );
}
