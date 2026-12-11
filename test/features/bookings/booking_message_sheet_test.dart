import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/core/localization/app_localizations.dart';
import 'package:roompilot_flutter/features/bookings/presentation/booking_message_sheet.dart';
import 'package:roompilot_flutter/features/bookings/services/booking_message_parser.dart';

void main() {
  for (final lang in supportedLanguageCodes) {
    testWidgets('review and explicit apply fit narrow screen: $lang',
        (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      BookingMessageDraft? result;
      var returned = false;
      final l10n = AppLocalizations(Locale(lang));
      await tester.pumpWidget(MaterialApp(
        locale: Locale(lang),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizationsDelegate(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate
        ],
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () async {
                      result = await showModalBottomSheet<BookingMessageDraft>(
                          context: context,
                          isScrollControlled: true,
                          builder: (_) =>
                              const BookingMessageSheet(currency: 'EUR'));
                      returned = true;
                    },
                    child: const Text('Open')))),
      ));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('bookingMessageInput')),
          'John, 12–15 July 2027, total 450 EUR');
      await tester.tap(find.text(l10n.t('messageBookingReview')));
      await tester.pumpAndSettle();
      expect(returned, isFalse);
      expect(result, isNull);
      expect(find.textContaining('450.00 EUR'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('applyBookingMessage')));
      await tester.tap(find.byKey(const Key('applyBookingMessage')));
      await tester.pumpAndSettle();
      expect(result!.checkIn, DateTime(2027, 7, 12));
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('currency mismatch blocks applying a price-only draft',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        localizationsDelegates: const [AppLocalizationsDelegate()],
        home: const Scaffold(body: BookingMessageSheet(currency: 'TRY'))));
    await tester.enterText(
        find.byKey(const Key('bookingMessageInput')), 'total 450 EUR');
    await tester.tap(find.text('Review suggested fields'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('applyBookingMessage')))
            .onPressed,
        isNull);
    expect(find.textContaining('currency differs'), findsOneWidget);
    await tester.enterText(
        find.byKey(const Key('bookingMessageInput')), 'John');
    await tester.pump();
    expect(find.byKey(const Key('applyBookingMessage')), findsNothing);
  });
}
