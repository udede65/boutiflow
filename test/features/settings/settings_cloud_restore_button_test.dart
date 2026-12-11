import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/core/localization/app_localizations.dart';
import 'package:roompilot_flutter/features/settings/settings_cloud_restore_button.dart';

void main() {
  for (final code in supportedLanguageCodes) {
    for (final premium in [false, true]) {
      testWidgets('$code premium=$premium uses the correct label and action',
          (tester) async {
        var taps = 0;
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final l10n = AppLocalizations(Locale(code));
        await tester.pumpWidget(MaterialApp(
          locale: Locale(code),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: ListTile(
              leading: const Icon(Icons.cloud_download_rounded),
              title: Text(l10n.t('restoreFromCloud')),
              subtitle: Text(l10n.t('restoreFromCloudSubtitle')),
              trailing: SettingsCloudRestoreButton(
                isPremium: premium,
                onPressed: () => taps++,
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.lock_outline_rounded),
            premium ? findsNothing : findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(SettingsCloudRestoreButton),
            matching:
                find.text(l10n.t(premium ? 'restoreFromCloud' : 'premium')),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.tap(find.byType(ElevatedButton));
        expect(taps, 1);
      });
    }
  }
}
