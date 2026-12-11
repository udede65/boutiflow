import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/core/localization/app_localizations.dart';
import 'package:roompilot_flutter/core/theme/app_theme.dart';
import 'package:roompilot_flutter/features/settings/settings_cloud_backup_upsell.dart';

void main() {
  for (final code in supportedLanguageCodes) {
    for (final dark in [false, true]) {
      for (final scale in [1.0, 1.5]) {
        testWidgets('$code dark=$dark scale=$scale remains readable and usable',
            (tester) async {
          tester.view.physicalSize = const Size(320, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          var upgradeCount = 0;
          final l10n = AppLocalizations(Locale(code));

          await tester.pumpWidget(MaterialApp(
            theme: dark ? AppTheme.dark() : AppTheme.light(),
            locale: Locale(code),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizationsDelegate(),
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: SettingsCloudBackupUpsell(
                  onUpgrade: () => upgradeCount++,
                ),
              ),
            ),
          ));
          await tester.pumpAndSettle();

          final title = find.text(l10n.t('cloudBackupUpsellTitle'));
          final description = find.text(l10n.t('cloudBackupUpsellDescription'));
          expect(title, findsOneWidget);
          expect(description, findsOneWidget);
          expect(l10n.t('cloudBackupUpsellTitle'),
              isNot('cloudBackupUpsellTitle'));
          expect(l10n.t('cloudBackupUpsellDescription'),
              isNot('cloudBackupUpsellDescription'));
          expect(tester.widget<Text>(title).style?.color, Colors.black);
          expect(tester.widget<Text>(description).style?.color, Colors.black);
          expect(tester.takeException(), isNull);

          await tester.ensureVisible(find.byType(FilledButton));
          await tester.tap(find.byType(FilledButton));
          expect(upgradeCount, 1);
        });
      }
    }
  }
}
