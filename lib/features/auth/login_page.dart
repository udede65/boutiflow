import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/theme/neo_brutalist_theme.dart';
import '../../services/revenuecat_service.dart';
import '../../services/supabase_auth_service.dart';
import 'premium_entitlement.dart';
import '../../state/app_state.dart';
import '../../services/providers.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  bool _isLoading = false;
  String? _errorMessage;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      backgroundColor: NeoBrutalistTheme.cream,
      body: SafeArea(
        child: Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const SizedBox(height: 60),

              // === LOGO ===
              Container(
                width: 120,
                height: 120,
                decoration:
                    NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.yellow),
                child: const Icon(
                  Icons.hotel_rounded,
                  size: 60,
                  color: NeoBrutalistTheme.black,
                ),
              ),
              const SizedBox(height: 24),

              // === TITLE ===
              Text(
                'BOUTIFLOW',
                style: NeoBrutalistTheme.displayMedium,
              ),
              const SizedBox(height: 8),
              Text(
                l10n.t('appTagline'),
                style: NeoBrutalistTheme.bodyLarge.copyWith(
                  color: NeoBrutalistTheme.grey,
                ),
              ),
              const SizedBox(height: 60),

              // === ERROR MESSAGE ===
              if (_errorMessage != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: NeoBrutalistTheme.red.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: NeoBrutalistTheme.red, width: 2),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: NeoBrutalistTheme.bodyMedium
                        .copyWith(color: NeoBrutalistTheme.red),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 24),
              ],

              // === APPLE LOGIN ===
              NeoCard(
                color: NeoBrutalistTheme.white,
                child: Column(
                  children: [
                    if (_useGoogleSignIn)
                      _SocialLoginButton(
                        key: const Key('login-google-button'),
                        icon: Icons.g_mobiledata_rounded,
                        label: l10n.t('loginWithGoogle'),
                        color: NeoBrutalistTheme.black,
                        isLoading: _isLoading,
                        onTap: () => _signIn(
                          (auth) => auth.signInWithGoogle(),
                        ),
                      )
                    else
                      _SocialLoginButton(
                        key: const Key('login-apple-button'),
                        icon: Icons.apple_rounded,
                        label: l10n.t('loginWithApple'),
                        color: NeoBrutalistTheme.black,
                        isLoading: _isLoading,
                        onTap: () => _signIn(
                          (auth) => auth.signInWithApple(),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // === INFO TEXT ===
              Text(
                l10n.t('termsAcceptance'),
                style: NeoBrutalistTheme.bodyMedium.copyWith(
                  color: NeoBrutalistTheme.grey,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        Positioned(
          top: 12,
          left: 16,
          child: GestureDetector(
            key: const Key('login-back-button'),
            behavior: HitTestBehavior.opaque,
            onTap: () {
              context.go('/language-selection');
            },
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: NeoBrutalistTheme.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: NeoBrutalistTheme.black, width: 3),
                boxShadow: NeoBrutalistTheme.brutalistShadowSmall,
              ),
              child: const Center(
                child: Icon(
                  Icons.arrow_back_rounded,
                  color: NeoBrutalistTheme.black,
                  size: 24,
                ),
              ),
            ),
          ),
        ),
      ],
        ),
      ),
    );
  }

  String _getCleanErrorMessage(dynamic error, AppLocalizations l10n) {
    final errorStr = error.toString();

    // Check for Apple Sign In Cancellation
    if (errorStr.contains('AuthorizationErrorCode.canceled') ||
        errorStr.contains('error 1001') ||
        errorStr.contains('Canceled') ||
        errorStr.contains('cancelled') ||
        errorStr.contains('canceled')) {
      return l10n.t('appleSignInCancelled');
    }

    // Check for Network Issues
    if (errorStr.contains('SocketException') ||
        errorStr.contains('NetworkImageLoadException') ||
        errorStr.contains('network') ||
        errorStr.contains('connection') ||
        errorStr.contains('TimeoutException')) {
      return l10n.t('appleSignInNetworkError');
    }

    // Default fallback or simplified message
    return l10n.t('appleSignInGeneralError');
  }

  /// Android has no native Apple sign-in, so it uses Google instead.
  bool get _useGoogleSignIn =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> _signIn(
    Future<AuthResult> Function(SupabaseAuthService auth) signIn,
  ) async {
    final l10n = context.l10n;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await signIn(ref.read(supabaseAuthServiceProvider));

      if (result.success) {
        await _handleSuccessfulLogin(result.email);
      } else {
        setState(() =>
            _errorMessage = _getCleanErrorMessage(result.error ?? 'signInFailedOrCancelled', l10n));
      }
    } catch (e) {
      setState(() => _errorMessage = _getCleanErrorMessage(e, l10n));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleSuccessfulLogin(String? email) async {
    final service = ref.read(boutiFlowServiceProvider);
    final cloudSync = ref.read(cloudSyncServiceProvider);
    final revenueCat = ref.read(revenuecatServiceProvider);
    final appState = ref.read(appStateProvider.notifier);
    final languageCode = ref.read(appStateProvider).selectedLocale ??
        Localizations.localeOf(context).languageCode;

    Future<void> restoreLocalSession(String hotelId) async {
      final user = await service.restoreOrCreateSocialUser(
        email: email,
        languageCode: languageCode,
      );
      if (user != null) {
        appState.restoreSession(user, preferredLanguageCode: languageCode);
      }
      await revenueCat.identify(hotelId);
    }

    final localHotel = await service.getHotel();

    if (localHotel != null &&
        localHotel['name'] != null &&
        localHotel['name'].toString().isNotEmpty) {
      final hotelId = localHotel['id']?.toString() ?? '';
      await restoreLocalSession(hotelId);
      
      // Always link user to the hotel ID in Supabase (metadata + public tables) even for free tier users
      await cloudSync.linkCurrentUserToHotel(hotelId);

      // Full cloud restore is a paid feature: require a verified RevenueCat
      // entitlement (not a cached flag or a client-written cloud field).
      if (await verifyPremiumEntitlement(revenueCat)) {
        await cloudSync.restoreFromCloud(hotelId);
      }
      if (mounted) context.go('/dashboard');
      return;
    }

    try {
      final cloudHotelId = await cloudSync.findHotelIdFromCloud();

      if (cloudHotelId != null) {
        await revenueCat.identify(cloudHotelId);
        // Gate on a verified RevenueCat entitlement only. public.users.plan
        // is written by the app itself and must never unlock paid access.
        final hasPremium = await verifyPremiumEntitlement(
          revenueCat,
          restoreReceipts: true,
        );

        await cloudSync.restoreBusinessProfileFromCloud(cloudHotelId);

        if (hasPremium) {
          await cloudSync.linkCurrentUserToHotel(cloudHotelId);
          await cloudSync.restoreFromCloud(cloudHotelId);
          await restoreLocalSession(cloudHotelId);
          if (mounted) context.go('/dashboard');
          return;
        }

        if (mounted) context.go('/paywall');
        return;
      }
    } catch (e) {
      debugPrint('Cloud restore check error: $e');
    }

    // New user - go to onboarding (hotel setup). The Apple identity is the
    // login; onboarding only asks for business details.
    if (mounted) context.go('/signup');
  }
}

class _SocialLoginButton extends StatelessWidget {
  const _SocialLoginButton({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.isLoading,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final bool isLoading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isLoading ? null : onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: NeoBrutalistTheme.black, width: 3),
          boxShadow: NeoBrutalistTheme.brutalistShadowSmall,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isLoading)
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: NeoBrutalistTheme.white,
                ),
              )
            else ...[
              Icon(icon, color: NeoBrutalistTheme.white, size: 24),
              const SizedBox(width: 12),
              Text(
                label,
                style: NeoBrutalistTheme.titleMedium.copyWith(
                  color: NeoBrutalistTheme.white,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
