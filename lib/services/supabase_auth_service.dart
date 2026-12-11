import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SupabaseAuthService {
  static const String _supabaseUrl = 'https://poggjnbcysagdumhszex.supabase.co';
  static const String _supabaseAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBvZ2dqbmJjeXNhZ2R1bWhzemV4Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzMyNTQ4MDEsImV4cCI6MjA4ODgzMDgwMX0.qH0Z0PWCIVI7nEyNjbX9XiAT6PVj47rW9_zH5zl8us4';

  static const String _userIdKey = 'supabase_user_id';
  static const String _userEmailKey = 'supabase_user_email';
  static const String _isLoggedInKey = 'is_logged_in';

  static bool _initialized = false;

  SupabaseClient get client => Supabase.instance.client;

  /// Initialize Supabase (call once at app startup)
  static Future<void> initialize() async {
    if (_initialized) return;
    try {
      await Supabase.initialize(
        url: _supabaseUrl,
        anonKey: _supabaseAnonKey,
      );
      _initialized = true;
      debugPrint('Supabase Auth initialized successfully');
    } catch (e) {
      debugPrint('Supabase Auth init error: $e');
    }
  }

  /// Check if user has an existing session
  Future<bool> hasActiveSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final isLoggedIn = prefs.getBool(_isLoggedInKey) ?? false;

      if (!isLoggedIn) return false;

      // Check Supabase session
      final session = client.auth.currentSession;
      if (session != null) {
        return true;
      }

      // Session expired, clear local storage
      await _clearSession();
      return false;
    } catch (e) {
      debugPrint('Session check error: $e');
      return false;
    }
  }

  /// Get current user info
  User? get currentUser => client.auth.currentUser;

  /// Get stored user email
  Future<String?> getStoredUserEmail() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_userEmailKey);
  }

  /// Sign in with Apple
  Future<AuthResult> signInWithApple() async {
    try {
      // Generate nonce for security
      final rawNonce = _generateNonce();
      final hashedNonce = sha256.convert(utf8.encode(rawNonce)).toString();

      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        nonce: hashedNonce,
      );

      final idToken = credential.identityToken;
      if (idToken == null) {
        return AuthResult(success: false, error: 'apple_identity_token_missing');
      }

      // Sign in with Supabase using Apple token
      final response = await client.auth.signInWithIdToken(
        provider: OAuthProvider.apple,
        idToken: idToken,
        nonce: rawNonce,
      );

      if (response.user != null) {
        await _saveSession(response.user!);
        return AuthResult(
          success: true,
          userId: response.user!.id,
          email: response.user!.email ?? credential.email,
        );
      }

      return AuthResult(success: false, error: 'supabase_sign_in_failed');
    } catch (e) {
      debugPrint('Apple sign in error: $e');
      return AuthResult(success: false, error: e.toString());
    }
  }

  /// Deep link Supabase sends the browser back to after Google sign-in.
  /// Must be listed under Auth → URL Configuration → Redirect URLs and match
  /// the intent filter in AndroidManifest.xml.
  static const String oauthRedirectUrl = 'com.boutiflow.app://login-callback';

  /// Sign in with Google through Supabase's browser OAuth flow (used on
  /// Android, where native Apple sign-in is unavailable).
  Future<AuthResult> signInWithGoogle() async {
    final completer = Completer<AuthResult>();
    StreamSubscription<AuthState>? authSub;
    AppLifecycleListener? lifecycle;
    Timer? cancelTimer;

    void finish(AuthResult result) {
      if (!completer.isCompleted) completer.complete(result);
    }

    try {
      authSub = client.auth.onAuthStateChange.listen((data) async {
        final session = data.session;
        if (data.event == AuthChangeEvent.signedIn && session != null) {
          await _saveSession(session.user);
          finish(AuthResult(
            success: true,
            userId: session.user.id,
            email: session.user.email,
          ));
        }
      }, onError: (Object e) {
        finish(AuthResult(success: false, error: e.toString()));
      });

      // The browser returns to the app either through the deep link (session
      // arrives shortly after) or because the user closed it. Give the code
      // exchange time to finish before treating the return as a cancel.
      lifecycle = AppLifecycleListener(onResume: () {
        cancelTimer?.cancel();
        cancelTimer = Timer(const Duration(seconds: 10), () {
          finish(AuthResult(success: false, error: 'cancelled'));
        });
      });

      final launched = await client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: oauthRedirectUrl,
      );
      if (!launched) {
        finish(AuthResult(success: false, error: 'google_launch_failed'));
      }

      return await completer.future.timeout(
        const Duration(minutes: 5),
        onTimeout: () => AuthResult(success: false, error: 'cancelled'),
      );
    } catch (e) {
      debugPrint('Google sign in error: $e');
      return AuthResult(success: false, error: e.toString());
    } finally {
      cancelTimer?.cancel();
      lifecycle?.dispose();
      await authSub?.cancel();
    }
  }

  /// Sign out
  Future<void> signOut() async {
    try {
      await client.auth.signOut();
      await _clearSession();
    } catch (e) {
      debugPrint('Sign out error: $e');
    }
  }

  /// Save session to local storage
  Future<void> _saveSession(User user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_userIdKey, user.id);
    await prefs.setString(_userEmailKey, user.email ?? '');
    await prefs.setBool(_isLoggedInKey, true);
  }

  /// Clear session from local storage
  Future<void> _clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_userIdKey);
    await prefs.remove(_userEmailKey);
    await prefs.setBool(_isLoggedInKey, false);
  }

  /// Generate random nonce for Apple Sign In
  String _generateNonce([int length = 32]) {
    const charset =
        '0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._';
    final random = Random.secure();
    return List.generate(length, (_) => charset[random.nextInt(charset.length)])
        .join();
  }
}

class AuthResult {
  final bool success;
  final String? userId;
  final String? email;
  final String? error;

  AuthResult({
    required this.success,
    this.userId,
    this.email,
    this.error,
  });
}
