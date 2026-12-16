import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/core/localization/app_localizations.dart';
import 'package:roompilot_flutter/features/settings/settings_dialogs.dart';
import 'package:roompilot_flutter/services/backup_service.dart';

Widget _app(Widget child, {Locale locale = const Locale('en')}) {
  return MaterialApp(
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizationsDelegate(),
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Scaffold(body: child),
  );
}

void main() {
  group('backupImportMessage', () {
    final en = AppLocalizations(const Locale('en'));

    test('cancelling the picker shows no message', () {
      expect(
        backupImportMessage(
            en, const BackupImportResult(BackupImportStatus.cancelled)),
        isNull,
      );
    });

    test('success and every error get a friendly localized message', () {
      expect(
        backupImportMessage(
            en, const BackupImportResult(BackupImportStatus.imported)),
        en.t('dataRestored'),
      );
      for (final status in [
        BackupImportStatus.invalidFile,
        BackupImportStatus.unsupportedVersion,
        BackupImportStatus.failed,
      ]) {
        final message = backupImportMessage(en, BackupImportResult(status));
        expect(message, isNotNull);
        expect(message, isNot(startsWith('sec')), reason: '$status');
        expect(message, isNot(contains('Exception')));
      }
    });

    test('free plan refusal explains the room count and limit', () {
      final message = backupImportMessage(
        en,
        const BackupImportResult(
          BackupImportStatus.exceedsFreePlan,
          roomCount: 5,
          bookingCount: 12,
        ),
      )!;
      expect(message, contains('5 rooms'));
      expect(message, contains('(2)'));
      // Bookings are unlimited on the free plan, so they are not a reason
      // to refuse the restore and are not mentioned.
      expect(message, isNot(contains('bookings')));
      expect(message, contains('Nothing was imported'));
    });
  });

  group('showTypedConfirmationDialog', () {
    Future<bool?> open(WidgetTester tester, {Locale? locale}) async {
      bool? result;
      await tester.pumpWidget(_app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showTypedConfirmationDialog(
                context,
                title: 'Delete account and cloud data',
                body: 'Cloud backup and account are permanently deleted.',
                confirmWord: locale?.languageCode == 'tr' ? 'SİL' : 'DELETE',
                confirmLabel: 'Delete permanently',
              );
            },
            child: const Text('open'),
          ),
        ),
        locale: locale ?? const Locale('en'),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return result;
    }

    FilledButton confirmButton(WidgetTester tester) => tester.widget(
        find.byKey(const Key('typed-confirmation-confirm')));

    testWidgets('confirm is disabled until the word is typed', (tester) async {
      await open(tester);
      expect(
        find.text('Cloud backup and account are permanently deleted.'),
        findsOneWidget,
      );
      expect(confirmButton(tester).onPressed, isNull);

      await tester.enterText(
          find.byKey(const Key('typed-confirmation-field')), 'delet');
      await tester.pump();
      expect(confirmButton(tester).onPressed, isNull);

      await tester.enterText(
          find.byKey(const Key('typed-confirmation-field')), 'delete');
      await tester.pump();
      expect(confirmButton(tester).onPressed, isNotNull);
    });

    testWidgets('returns true only when confirmed', (tester) async {
      bool? result;
      await tester.pumpWidget(_app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showTypedConfirmationDialog(
                context,
                title: 't',
                body: 'b',
                confirmWord: 'DELETE',
                confirmLabel: 'Delete permanently',
              );
            },
            child: const Text('open'),
          ),
        ),
      ));

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(result, isFalse);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const Key('typed-confirmation-field')), 'DELETE');
      await tester.pump();
      await tester.tap(find.text('Delete permanently'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Turkish dotted capital I is accepted', (tester) async {
      await open(tester, locale: const Locale('tr'));
      await tester.enterText(
          find.byKey(const Key('typed-confirmation-field')), 'sil');
      await tester.pump();
      expect(confirmButton(tester).onPressed, isNotNull);
    });
  });
}
