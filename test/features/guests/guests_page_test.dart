import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/core/localization/app_localizations.dart';
import 'package:roompilot_flutter/core/theme/neo_brutalist_theme.dart';
import 'package:roompilot_flutter/features/guests/data/models/guest_model.dart';
import 'package:roompilot_flutter/features/guests/guests_page.dart';
import 'package:roompilot_flutter/features/guests/presentation/providers/guest_providers.dart';

void main() {
  Future<void> openGuests(WidgetTester tester, List<GuestModel> guests) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [guestListProvider.overrideWith((ref) => guests)],
        child: MaterialApp(
          locale: const Locale('tr'),
          theme: ThemeData.dark(),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const GuestsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('empty guests has one add action and its OCR form still opens',
      (tester) async {
    await openGuests(tester, []);

    final emptyTitle = find.text('İlk misafirinizi ekleyin');
    expect(emptyTitle, findsOneWidget);
    expect(find.byIcon(Icons.group_rounded), findsOneWidget);
    expect(find.image(const AssetImage('assets/app_icon.png')), findsOneWidget);
    expect(tester.getTopLeft(emptyTitle).dy, greaterThan(220));
    expect(
        find.textContaining('İletişim bilgilerini kaydedin'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.byIcon(Icons.add_rounded), findsNothing);
    final add = find.widgetWithText(FilledButton, 'Misafir Ekle');
    expect(add, findsOneWidget);
    await tester.tap(add);
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.camera_alt_rounded), findsOneWidget);
    expect(find.text('Kimlik Tara (OCR)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'birth date picker stays readable in dark mode and keeps selection',
      (tester) async {
    await openGuests(tester, []);
    await tester.tap(find.widgetWithText(FilledButton, 'Misafir Ekle'));
    await tester.pumpAndSettle();

    final birthDateField = find.byIcon(Icons.calendar_today_rounded);
    await tester.ensureVisible(birthDateField);
    await tester.tap(birthDateField);
    await tester.pumpAndSettle();

    final picker = find.byType(DatePickerDialog);
    final context = tester.element(find.byType(CalendarDatePicker));
    final localizations = MaterialLocalizations.of(context);
    final month = localizations.formatMonthYear(DateTime(2000));
    final monthLabel = tester.widget<Text>(find.text(month));
    final theme = Theme.of(context);
    expect(theme.datePickerTheme.backgroundColor, NeoBrutalistTheme.cream);
    expect(
        theme.datePickerTheme.headerBackgroundColor, NeoBrutalistTheme.yellow);
    final foreground = theme.colorScheme.onSurface;
    expect(foreground, NeoBrutalistTheme.black);
    expect(monthLabel.style?.color, foreground);

    final nextMonth = find.widgetWithIcon(IconButton, Icons.chevron_right);
    expect(tester.widget<IconButton>(nextMonth).color, foreground);
    await tester.tap(nextMonth);
    await tester.pumpAndSettle();
    expect(
      find.text(localizations.formatMonthYear(DateTime(2000, 2))),
      findsOneWidget,
    );

    final day = find.descendant(of: picker, matching: find.text('15'));
    await tester.tap(day);
    await tester.pumpAndSettle();
    await tester
        .tap(find.widgetWithText(TextButton, localizations.okButtonLabel));
    await tester.pumpAndSettle();

    expect(picker, findsNothing);
    expect(
      find.text(localizations.formatCompactDate(DateTime(2000, 2, 15))),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('populated guests keeps search and a single header add action',
      (tester) async {
    await openGuests(tester, const [
      GuestModel(
        id: 'guest_1',
        userId: 'test',
        fullName: 'Deniz Kaya',
        phone: '+90 555 100 20 30',
      ),
    ]);

    expect(find.text('D'), findsOneWidget);
    expect(find.text('Deniz Kaya'), findsOneWidget);
    expect(find.text('+90 555 100 20 30'), findsOneWidget);
    expect(find.byTooltip('WhatsApp'), findsOneWidget);
    expect(find.byIcon(Icons.add_rounded), findsOneWidget);
    expect(find.text('İlk misafirinizi ekleyin'), findsNothing);

    final search = find.byType(TextField);
    await tester.enterText(search, 'eşleşme yok');
    await tester.pumpAndSettle();
    expect(find.text('Sonuç bulunamadı'), findsOneWidget);
    expect(find.byIcon(Icons.add_rounded), findsOneWidget);
    expect(search, findsOneWidget);
    expect(find.text('İlk misafirinizi ekleyin'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
