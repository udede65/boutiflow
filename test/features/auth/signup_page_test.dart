import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supa show User;

import 'package:roompilot_flutter/core/localization/app_localizations.dart';
import 'package:roompilot_flutter/data/database.dart' show AppDatabase;
import 'package:roompilot_flutter/features/auth/signup_page.dart';
import 'package:roompilot_flutter/services/boutiflow_service.dart';
import 'package:roompilot_flutter/services/providers.dart';
import 'package:roompilot_flutter/services/revenuecat_service.dart';
import 'package:roompilot_flutter/services/supabase_auth_service.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pumpSignup(
    WidgetTester tester, {
    required BoutiFlowService service,
    required Widget page,
  }) async {
    final router = GoRouter(
      initialLocation: '/signup',
      routes: [
        GoRoute(path: '/signup', builder: (_, __) => page),
        GoRoute(
            path: '/dashboard', builder: (_, __) => const Text('dashboard')),
        GoRoute(path: '/login', builder: (_, __) => const Text('login')),
      ],
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        boutiFlowServiceProvider.overrideWithValue(service),
        supabaseAuthServiceProvider.overrideWithValue(_NoSessionAuth()),
        revenuecatServiceProvider.overrideWithValue(_NullRevenueCat()),
      ],
      child: MaterialApp.router(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizationsDelegate(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        routerConfig: router,
      ),
    ));
    await tester.pump();
  }

  testWidgets('Apple users only enter business details', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final service = BoutiFlowService(db);

    await pumpSignup(
      tester,
      service: service,
      page: const SignupPage(
        isAppleSignIn: true,
        appleEmail: 'owner@privaterelay.appleid.com',
      ),
    );

    expect(find.byType(TextFormField), findsOneWidget);
    expect(find.textContaining('owner@privaterelay.appleid.com'),
        findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'Apple Hotel');
    await tester.tap(find.byType(ElevatedButton));
    await tester.pumpAndSettle();

    expect(find.text('dashboard'), findsOneWidget);
    final user = await service.getLoggedInUser();
    expect(user?.email, 'owner@privaterelay.appleid.com');
    expect(user?.hotelName, 'Apple Hotel');
  });

  testWidgets('a failing signup shows a localized error', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await pumpSignup(
      tester,
      service: _FailingService(db),
      page: const SignupPage(isAppleSignIn: true),
    );

    await tester.enterText(find.byType(TextFormField), 'Broken Hotel');
    await tester.tap(find.byType(ElevatedButton));
    await tester.pumpAndSettle();

    final message =
        AppLocalizations(const Locale('en')).t('secSignupFailed');
    expect(find.byKey(const Key('signup-error')), findsOneWidget);
    expect(find.text(message), findsWidgets);
    expect(find.text('dashboard'), findsNothing);
  });

  testWidgets('without an Apple session the email form is kept',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await pumpSignup(
      tester,
      service: BoutiFlowService(db),
      page: const SignupPage(),
    );

    expect(find.byType(TextFormField), findsNWidgets(3));
  });
}

class _FailingService extends BoutiFlowService {
  _FailingService(super.db);

  @override
  Future<void> registerUser({
    required String email,
    required String password,
    required String hotelName,
    required String languageCode,
    String? currency,
  }) async {
    throw Exception('disk full');
  }
}

class _NoSessionAuth extends SupabaseAuthService {
  @override
  supa.User? get currentUser => null;
}

class _NullRevenueCat extends RevenueCatService {
  @override
  Future<void> identify(String customerUserId) async {}

  @override
  Future<bool?> fetchProAccess() async => null;
}
