import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/core/localization/app_localizations.dart';

void main() {
  test('booking validation errors are translated in every app language', () {
    const keys = [
      'bookingInvalidDateRange',
      'bookingRoomConflict',
      'bookingGuestConflict',
    ];

    for (final languageCode in supportedLanguageCodes) {
      final l10n = AppLocalizations(Locale(languageCode));
      for (final key in keys) {
        expect(
          l10n.t(key),
          isNot(key),
          reason: '$languageCode should translate $key',
        );
      }
    }
  });

  test('upperText brand name casing tr/en validation', () {
    final l10nTr = AppLocalizations(const Locale('tr'));
    final l10nEn = AppLocalizations(const Locale('en'));

    expect(l10nTr.upperText('BoutiFlow'), 'BOUTIFLOW');
    expect(l10nTr.upperText('boutiflow'), 'BOUTIFLOW');
    expect(l10nTr.upperText('BoutiFlow Oteli'), 'BOUTIFLOW OTELİ');

    expect(l10nEn.upperText('BoutiFlow'), 'BOUTIFLOW');
    expect(l10nEn.upperText('boutiflow'), 'BOUTIFLOW');
  });

  test('booking check-in and check-out notification reminders are translated in every app language', () {
    const keys = [
      'checkInReminderTitle',
      'checkInReminderBody',
      'checkOutReminderTitle',
      'checkOutReminderBody',
    ];

    for (final languageCode in supportedLanguageCodes) {
      final l10n = AppLocalizations(Locale(languageCode));
      for (final key in keys) {
        expect(
          l10n.t(key),
          isNot(key),
          reason: '$languageCode should translate $key',
        );
      }
    }
  });
}
