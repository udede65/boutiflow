import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/core/localization/app_localizations.dart';
import 'package:roompilot_flutter/core/localization/store_text.dart';

const _storeKeys = [
  'paywallLifetimeSubInfo',
  'paywallSubInfoBody',
  'paywallCancelAnytime',
  'paywallTrialSubInfo',
  'secDeleteAccountBody',
];

final _placeholder = RegExp(r'\{[a-z]+\}');
final _appleWords = RegExp(r'iTunes|App Store|App-Store|Apple|iPhone');

void main() {
  test('host tests resolve the App Store wording', () {
    expect(usesGooglePlayStoreText, isFalse);
    expect(googlePlayRateTitle('en'), isNull);
  });

  for (final lang in supportedLanguageCodes) {
    group('Google Play wording ($lang)', () {
      final l10n = AppLocalizations(Locale(lang));

      for (final key in _storeKeys) {
        test(key, () {
          final base = l10n.t(key);
          final play = googlePlayStoreText(lang, key, base);

          expect(play, isNotNull);
          expect(play, matches(RegExp('Google[ -]Play')));
          expect(play, isNot(matches(_appleWords)));
          expect(
            _placeholder.allMatches(play!).map((m) => m[0]).toSet(),
            _placeholder.allMatches(base).map((m) => m[0]).toSet(),
          );
        });
      }

      test('account deletion keeps the data warning paragraph', () {
        final base = l10n.t('secDeleteAccountBody');
        final play = googlePlayStoreText(lang, 'secDeleteAccountBody', base)!;
        final firstParagraph = base.substring(0, base.lastIndexOf('\n\n'));

        expect(play, startsWith(firstParagraph));
      });
    });
  }

  test('keys without a Google Play variant keep their text', () {
    expect(googlePlayStoreText('en', 'paywallBuyNow', 'Buy Now'), isNull);
  });
}
