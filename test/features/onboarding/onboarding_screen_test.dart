import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:roompilot_flutter/core/localization/app_localizations.dart';
import 'package:roompilot_flutter/features/auth/language_selection_screen.dart';
import 'package:roompilot_flutter/features/onboarding/onboarding_preview.dart';
import 'package:roompilot_flutter/features/onboarding/onboarding_screen.dart';

void main() {
  const overviewTitles = {
    'en': 'HOTEL & PROPERTY',
    'tr': 'OTEL & TESİS YÖNETİMİ',
    'de': 'HOTELVERWALTUNG',
    'ru': 'УПРАВЛЕНИЕ ОТЕЛЕМ',
    'fr': 'GESTION HÔTELIÈRE',
    'es': 'GESTIÓN DE ALOJAMIENTOS',
    'uk': 'ГОТЕЛЬ І САДИБА',
  };

  test('builds the four-step tour in the intended order for every language',
      () {
    for (final entry in overviewTitles.entries) {
      final slides = buildOnboardingSlides(AppLocalizations(Locale(entry.key)));

      expect(slides.first.title, entry.value, reason: entry.key);
      expect(
        slides.map((slide) => slide.preview),
        OnboardingPreviewKind.values,
        reason: entry.key,
      );
    }
  });

  test('non-English onboarding slides avoid leftover English UI words', () {
    const forbiddenByLanguage = {
      'tr': ['occupancy'],
      'de': ['Housekeeping', 'Status', 'Free-Plan', 'Cloud', 'sync'],
      'ru': ['sync'],
      'fr': ['sync', 'cloud'],
      'es': ['offline first', 'sync'],
      'uk': ['sync', 'cloud', 'offline'],
    };

    for (final entry in forbiddenByLanguage.entries) {
      final slideText =
          buildOnboardingSlides(AppLocalizations(Locale(entry.key)))
              .expand(
                (slide) => [
                  slide.title,
                  slide.subtitle,
                ],
              )
              .join(' ');

      for (final word in entry.value) {
        expect(
          slideText,
          isNot(contains(word)),
          reason: '$word should not remain in ${entry.key} onboarding copy',
        );
      }
    }
  });

  testWidgets('renders the Turkish onboarding tour on a phone viewport',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizationsDelegate(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const OnboardingScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1/4'), findsOneWidget);
    expect(find.text(overviewTitles['tr']!), findsWidgets);
    expect(find.text('İLERİ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders all preview cards in every language on a small phone',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final entry in overviewTitles.entries) {
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(entry.key),
          locale: Locale(entry.key),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (_, child) => MediaQuery.withClampedTextScaling(
            minScaleFactor: 1.3,
            child: child!,
          ),
          home: const OnboardingScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final l10n = AppLocalizations(Locale(entry.key));
      final slides = buildOnboardingSlides(l10n);
      for (final slide in slides) {
        final preview = find.byWidgetPredicate(
          (widget) =>
              widget is OnboardingPreview && widget.kind == slide.preview,
        );
        expect(preview, findsOneWidget, reason: entry.key);
        expect(find.text(slide.title), findsWidgets);
        expect(tester.takeException(), isNull,
            reason: '${entry.key} ${slide.preview}');
        if (slide != slides.last) {
          await tester.tap(find.text(l10n.upper('onboardingNext')));
          await tester.pumpAndSettle();
        }
      }
    }
  });

  testWidgets('returns to language selection from any onboarding slide',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final router = GoRouter(
      initialLocation: '/onboarding-intro',
      routes: [
        GoRoute(
          path: '/onboarding-intro',
          builder: (context, state) => const OnboardingScreen(),
        ),
        GoRoute(
          path: '/language-selection',
          builder: (context, state) => const LanguageSelectionScreen(),
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(
        locale: const Locale('tr'),
        routerConfig: router,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizationsDelegate(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('İLERİ'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('onboarding-language-back')));
    await tester.pumpAndSettle();

    expect(find.byType(LanguageSelectionScreen), findsOneWidget);
  });
}
