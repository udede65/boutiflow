import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/localization/app_localizations.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/app_system_ui.dart';
import 'router/app_router.dart';
import 'state/app_state.dart';
import 'services/ical_auto_refresh.dart';

final _appMessenger = GlobalKey<ScaffoldMessengerState>();

class BoutiFlowApp extends ConsumerWidget {
  const BoutiFlowApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final appState = ref.watch(appStateProvider);
    final localeCode = appState.selectedLocale ?? appState.user?.languageCode;

    return MaterialApp.router(
      title: 'BoutiFlow',
      scaffoldMessengerKey: _appMessenger,
      builder: (context, child) => AnnotatedRegion(
        value: appStatusBarStyle,
        child: IcalAutoRefresh(
          onConflict: (message) => _appMessenger.currentState?.showSnackBar(
            SnackBar(content: Text(message)),
          ),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: appState.themeMode,
      routerConfig: router,
      // Before a language is chosen (first launch), follow the device
      // language when it is supported; Flutter falls back to English.
      locale: localeCode == null ? null : Locale(localeCode),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}

class KeyboardDismissSurface extends StatelessWidget {
  final Widget child;
  const KeyboardDismissSurface({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        final currentFocus = FocusScope.of(context);
        if (!currentFocus.hasPrimaryFocus && currentFocus.focusedChild != null) {
          FocusManager.instance.primaryFocus?.unfocus();
        }
      },
      child: child,
    );
  }
}
