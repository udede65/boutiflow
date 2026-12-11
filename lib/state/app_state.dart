import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/localization/language_preferences.dart';
import '../services/providers.dart';
import '../services/revenuecat_service.dart';

import '../core/models/entities.dart';

import 'package:flutter/material.dart';

class AppState {
  const AppState({
    required this.isAuthenticated,
    this.user,
    this.selectedLocale,
    this.themeMode = ThemeMode.system,
    this.backupReminders = true,
  });

  final bool isAuthenticated;
  final UserProfile? user;
  final String? selectedLocale;
  final ThemeMode themeMode;
  final bool backupReminders;

  AppState copyWith({
    bool? isAuthenticated,
    UserProfile? user,
    String? selectedLocale,
    ThemeMode? themeMode,
    bool? backupReminders,
  }) {
    return AppState(
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      user: user ?? this.user,
      selectedLocale: selectedLocale ?? this.selectedLocale,
      themeMode: themeMode ?? this.themeMode,
      backupReminders: backupReminders ?? this.backupReminders,
    );
  }
}

class AppStateNotifier extends Notifier<AppState> {
  @override
  AppState build() => const AppState(isAuthenticated: false);

  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    final service = ref.read(boutiFlowServiceProvider);
    final user = await service.loginUser(email, password);

    if (user != null) {
      final languageCode = resolveSessionLocale(
        state.selectedLocale,
        user.languageCode,
      );
      state = state.copyWith(
        isAuthenticated: true,
        user: user.copyWith(languageCode: languageCode),
        selectedLocale: languageCode,
      );
      unawaited(LanguagePreferences.saveSelectedLanguage(languageCode));
      unawaited(reconcilePremiumAccess());
      return true;
    }
    return false;
  }

  Future<void> register({
    required String email,
    required String password,
    required String hotelName,
    required String languageCode,
  }) async {
    final service = ref.read(boutiFlowServiceProvider);
    await service.registerUser(
      email: email,
      password: password,
      hotelName: hotelName,
      languageCode: languageCode,
    );

    // Auto login after register
    await signIn(email: email, password: password);

    // If logged in with Supabase Auth (e.g. Apple Sign-In), link to hotel in cloud
    final supabaseUser = ref.read(supabaseAuthServiceProvider).currentUser;
    if (supabaseUser != null) {
      final hotel = await service.getHotel();
      if (hotel != null) {
        final hotelId = hotel['id']?.toString() ?? '';
        await ref.read(cloudSyncServiceProvider).linkCurrentUserToHotel(hotelId);
      }
    }
  }

  /// Creates the local business + owner for a user who signed in with Apple.
  ///
  /// Apple is the only login, so the user never types an email or password:
  /// the Apple email is used when available and the local password is an
  /// internal random secret that is never shown to the user.
  Future<void> registerSocialAccount({
    required String hotelName,
    required String languageCode,
    String? email,
  }) async {
    final trimmed = email?.trim() ?? '';
    final resolvedEmail = trimmed.contains('@')
        ? trimmed
        : 'social_${generateInternalPassword(length: 12).toLowerCase()}@boutiflow.local';
    await register(
      email: resolvedEmail,
      password: generateInternalPassword(),
      hotelName: hotelName,
      languageCode: languageCode,
    );
  }

  /// Restore session from existing user profile (for app restart)
  void restoreSession(UserProfile user, {String? preferredLanguageCode}) {
    final languageCode = resolveSessionLocale(
      preferredLanguageCode ?? state.selectedLocale,
      user.languageCode,
    );
    state = state.copyWith(
      isAuthenticated: true,
      user: user.copyWith(languageCode: languageCode),
      selectedLocale: languageCode,
    );
    unawaited(LanguagePreferences.saveSelectedLanguage(languageCode));
    unawaited(reconcilePremiumAccess());
  }

  Future<void> signOut() async {
    state = const AppState(isAuthenticated: false);
    await ref.read(supabaseAuthServiceProvider).signOut();
    await ref.read(revenuecatServiceProvider).logout();
  }

  void changeLanguage(String languageCode) {
    final user = state.user;
    if (user == null) return;
    state = state.copyWith(
      user: user.copyWith(languageCode: languageCode),
      selectedLocale: languageCode,
    );
    unawaited(LanguagePreferences.saveSelectedLanguage(languageCode));
  }

  void setLanguage(String languageCode) {
    state = state.copyWith(selectedLocale: languageCode);
    unawaited(LanguagePreferences.saveSelectedLanguage(languageCode));
  }

  void setThemeMode(ThemeMode mode) {
    state = state.copyWith(themeMode: mode);
  }

  void upgradePlan(PlanType plan) {
    final user = state.user;
    if (user == null) return;
    state = state.copyWith(user: user.copyWith(plan: plan));
    unawaited(_persistPlan(plan));
  }

  /// Aligns the local plan with RevenueCat, the only source of truth for paid
  /// access. A verified "no entitlement" downgrades a lapsed subscriber to
  /// free; an unverifiable result (offline, not configured) keeps the local
  /// plan. Cloud fields such as public.users.plan are never consulted.
  Future<bool?> reconcilePremiumAccess() async {
    final user = state.user;
    if (user == null || user.hotelId.trim().isEmpty) return null;

    try {
      final revenuecat = ref.read(revenuecatServiceProvider);
      await revenuecat.identify(user.hotelId);
      final hasPremiumAccess = await revenuecat.fetchProAccess();
      if (hasPremiumAccess == null) return null;

      final nextPlan = hasPremiumAccess
          ? (user.plan == PlanType.premiumPlus
              ? PlanType.premiumPlus
              : PlanType.premium)
          : PlanType.free;
      if (state.user?.plan != nextPlan) {
        upgradePlan(nextPlan);
      }
      return hasPremiumAccess;
    } catch (_) {
      // Preserve the local plan when RevenueCat cannot be reached.
      return null;
    }
  }

  Future<void> _persistPlan(PlanType plan) async {
    try {
      await ref.read(boutiFlowServiceProvider).updateCurrentUserPlan(plan.name);
    } catch (_) {
      // Keep local state even if persistence fails.
    }
  }

  void updateUserProfile(UserProfile user) {
    state = state.copyWith(user: user);
  }

  void toggleBackupReminders(bool enabled) {
    state = state.copyWith(backupReminders: enabled);
  }
}

final appStateProvider =
    NotifierProvider<AppStateNotifier, AppState>(AppStateNotifier.new);

String resolveSessionLocale(String? selectedLanguage, String userLanguage) {
  if (selectedLanguage != null &&
      LanguagePreferences.isSupportedLanguage(selectedLanguage)) {
    return selectedLanguage;
  }
  if (LanguagePreferences.isSupportedLanguage(userLanguage)) {
    return userLanguage;
  }
  return 'en';
}

const _internalPasswordAlphabet =
    'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789';

/// Cryptographically random secret for accounts whose real login is a social
/// identity provider (Sign in with Apple).
String generateInternalPassword({int length = 32}) {
  final random = Random.secure();
  return List.generate(
    length,
    (_) => _internalPasswordAlphabet[
        random.nextInt(_internalPasswordAlphabet.length)],
  ).join();
}
