import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supa show User;

import 'package:roompilot_flutter/core/models/entities.dart';
import 'package:roompilot_flutter/data/database.dart' show AppDatabase;
import 'package:roompilot_flutter/services/boutiflow_service.dart';
import 'package:roompilot_flutter/services/providers.dart';
import 'package:roompilot_flutter/services/revenuecat_service.dart';
import 'package:roompilot_flutter/services/supabase_auth_service.dart';
import 'package:roompilot_flutter/state/app_state.dart';

const _premiumUser = UserProfile(
  hotelId: 'hotel_1',
  email: 'owner@example.com',
  displayName: 'owner',
  hotelName: 'Bouti',
  languageCode: 'en',
  plan: PlanType.premium,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  ProviderContainer makeContainer(_FakeRevenueCat rc) {
    final db = AppDatabase(NativeDatabase.memory());
    final container = ProviderContainer(overrides: [
      boutiFlowServiceProvider.overrideWithValue(BoutiFlowService(db)),
      revenuecatServiceProvider.overrideWithValue(rc),
      supabaseAuthServiceProvider.overrideWithValue(_NoSessionAuth()),
    ]);
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    return container;
  }

  test('a lapsed subscriber is downgraded to free', () async {
    final container = makeContainer(_FakeRevenueCat(false));
    final notifier = container.read(appStateProvider.notifier);
    notifier.updateUserProfile(_premiumUser);

    expect(await notifier.reconcilePremiumAccess(), isFalse);
    expect(container.read(appStateProvider).user!.plan, PlanType.free);
  });

  test('an unverifiable RevenueCat result keeps the local plan', () async {
    final container = makeContainer(_FakeRevenueCat(null));
    final notifier = container.read(appStateProvider.notifier);
    notifier.updateUserProfile(_premiumUser);

    expect(await notifier.reconcilePremiumAccess(), isNull);
    expect(container.read(appStateProvider).user!.plan, PlanType.premium);
  });

  test('an active entitlement upgrades a free user', () async {
    final container = makeContainer(_FakeRevenueCat(true));
    final notifier = container.read(appStateProvider.notifier);
    notifier.updateUserProfile(_premiumUser.copyWith(plan: PlanType.free));

    expect(await notifier.reconcilePremiumAccess(), isTrue);
    expect(container.read(appStateProvider).user!.plan, PlanType.premium);
  });

  test('social signup uses the Apple email and an internal password',
      () async {
    final container = makeContainer(_FakeRevenueCat(null));
    final notifier = container.read(appStateProvider.notifier);

    await notifier.registerSocialAccount(
      hotelName: 'Apple Hotel',
      languageCode: 'en',
      email: 'apple@privaterelay.appleid.com',
    );

    final state = container.read(appStateProvider);
    expect(state.isAuthenticated, isTrue);
    expect(state.user!.email, 'apple@privaterelay.appleid.com');
    expect(state.user!.hotelName, 'Apple Hotel');
  });

  test('social signup without an Apple email still creates a session',
      () async {
    final container = makeContainer(_FakeRevenueCat(null));
    final notifier = container.read(appStateProvider.notifier);

    await notifier.registerSocialAccount(
      hotelName: 'Hidden Email Hotel',
      languageCode: 'en',
    );

    final state = container.read(appStateProvider);
    expect(state.isAuthenticated, isTrue);
    expect(state.user!.email, endsWith('@boutiflow.local'));
  });

  test('internal passwords are long and random', () {
    final a = generateInternalPassword();
    final b = generateInternalPassword();
    expect(a.length, 32);
    expect(a, isNot(b));
  });
}

class _FakeRevenueCat extends RevenueCatService {
  _FakeRevenueCat(this.result);
  final bool? result;

  @override
  Future<void> identify(String customerUserId) async {}

  @override
  Future<bool?> fetchProAccess() async => result;
}

class _NoSessionAuth extends SupabaseAuthService {
  @override
  supa.User? get currentUser => null;
}
