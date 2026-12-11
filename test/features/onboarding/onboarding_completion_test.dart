import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:roompilot_flutter/core/localization/app_localizations.dart';
import 'package:roompilot_flutter/features/onboarding/onboarding_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('finishing the intro tour goes to sign-in, not the paywall',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final router = GoRouter(initialLocation: '/onboarding-intro', routes: [
      GoRoute(
          path: '/onboarding-intro',
          builder: (_, __) => const OnboardingScreen()),
      GoRoute(
          path: '/login', builder: (_, __) => const Scaffold(body: Text('LOGIN'))),
      GoRoute(
          path: '/paywall',
          builder: (_, __) => const Scaffold(body: Text('PAYWALL'))),
    ]);
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    ));
    await tester.pumpAndSettle();

    final l10n = AppLocalizations(const Locale('en'));
    await tester.tap(find.text(l10n.upper('onboardingSkip')));
    await tester.pumpAndSettle();

    expect(onboardingCompletionRoute, '/login');
    expect(find.text('LOGIN'), findsOneWidget);
    expect(find.text('PAYWALL'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('has_seen_onboarding'), isTrue);
  });
}
