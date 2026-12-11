import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/localization/app_localizations.dart';
import '../../services/providers.dart';
import '../../state/app_state.dart';

class SignupPage extends ConsumerStatefulWidget {
  /// [isAppleSignIn] / [appleEmail] can be passed explicitly; when omitted the
  /// page detects an existing Supabase (Sign in with Apple) session itself.
  const SignupPage({super.key, this.isAppleSignIn, this.appleEmail});

  final bool? isAppleSignIn;
  final String? appleEmail;

  @override
  ConsumerState<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends ConsumerState<SignupPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _hotelNameController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _errorMessage;

  /// Users who arrived via Sign in with Apple only provide business details:
  /// Apple is their login, so no email/password is asked.
  late bool _isAppleSignIn = widget.isAppleSignIn ?? false;
  String? _appleEmail;

  @override
  void initState() {
    super.initState();
    _appleEmail = widget.appleEmail;
    if (widget.isAppleSignIn == null) {
      _detectAppleSession();
    }
  }

  Future<void> _detectAppleSession() async {
    final auth = ref.read(supabaseAuthServiceProvider);
    try {
      final user = auth.currentUser;
      if (user == null) return;
      var email = user.email;
      if (email == null || email.isEmpty) {
        email = await auth.getStoredUserEmail();
      }
      if (!mounted) return;
      setState(() {
        _isAppleSignIn = true;
        _appleEmail ??= (email != null && email.isNotEmpty) ? email : null;
      });
    } catch (_) {
      // Supabase not initialized (e.g. offline-only build): keep email form.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final selectedLocale = ref.watch(appStateProvider).selectedLocale ?? 'en';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Theme-aware colors
    final bgColors = isDark
        ? [const Color(0xFF1a1a2e), const Color(0xFF16213e)]
        : [const Color(0xFFF8FAFC), const Color(0xFFE2E8F0)];

    final cardColor = isDark ? Colors.white.withOpacity(0.05) : Colors.white;

    final textColor = isDark ? Colors.white : const Color(0xFF1E293B);
    final subtitleColor = isDark ? Colors.white54 : const Color(0xFF64748B);
    final borderColor = isDark ? Colors.white10 : const Color(0xFFE2E8F0);

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: bgColors,
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const SizedBox(height: 40),

                // Logo
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF2563EB), Color(0xFF7C3AED)],
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF2563EB).withOpacity(0.3),
                        blurRadius: 20,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.hotel_rounded,
                    size: 40,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 24),

                // Title
                Text(
                  l10n.t('createAccount'),
                  style: GoogleFonts.inter(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.t('appTagline'),
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    color: subtitleColor,
                  ),
                ),
                const SizedBox(height: 40),

                // Form Card
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: borderColor),
                    boxShadow: isDark
                        ? null
                        : [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.05),
                              blurRadius: 20,
                              offset: const Offset(0, 10),
                            ),
                          ],
                  ),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        // Hotel Name Field
                        _buildTextField(
                          controller: _hotelNameController,
                          label: l10n.t('hotelName'),
                          icon: Icons.business_rounded,
                          isDark: isDark,
                          validator: (value) =>
                              value != null && value.isNotEmpty
                                  ? null
                                  : l10n.t('nameRequired'),
                        ),
                        const SizedBox(height: 16),

                        if (_isAppleSignIn)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Row(
                              children: [
                                Icon(Icons.apple_rounded, color: subtitleColor),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _appleEmail != null
                                        ? l10n.tf('secSignupAppleWithEmail',
                                            {'email': _appleEmail})
                                        : l10n.t('secSignupAppleNoEmail'),
                                    style: GoogleFonts.inter(
                                        color: subtitleColor, fontSize: 13),
                                  ),
                                ),
                              ],
                            ),
                          ),

                        // Email Field
                        if (!_isAppleSignIn) ...[
                          _buildTextField(
                            controller: _emailController,
                            label: l10n.t('email'),
                            icon: Icons.email_rounded,
                            isDark: isDark,
                            keyboardType: TextInputType.emailAddress,
                            validator: (value) =>
                                value != null && value.contains('@')
                                    ? null
                                    : l10n.t('invalidEmail'),
                          ),
                          const SizedBox(height: 16),

                          // Password Field
                          _buildTextField(
                            controller: _passwordController,
                            label: l10n.t('password'),
                            icon: Icons.lock_rounded,
                            isDark: isDark,
                            obscureText: _obscurePassword,
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                                color: subtitleColor,
                              ),
                              onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword),
                            ),
                            validator: (value) =>
                                value != null && value.length >= 6
                                    ? null
                                    : l10n.t('minPasswordLength'),
                          ),
                        ],
                        if (_errorMessage != null) ...[
                          const SizedBox(height: 16),
                          Text(
                            _errorMessage!,
                            key: const Key('signup-error'),
                            style: GoogleFonts.inter(color: Colors.red),
                            textAlign: TextAlign.center,
                          ),
                        ],
                        const SizedBox(height: 32),

                        // Sign Up Button
                        SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: ElevatedButton(
                            onPressed: _isLoading
                                ? null
                                : () => _handleSignup(selectedLocale),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF2563EB),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              elevation: 0,
                            ),
                            child: _isLoading
                                ? const SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    l10n.t('signUp'),
                                    style: GoogleFonts.inter(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Login Link
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      l10n.t('alreadyHaveAccount'),
                      style: GoogleFonts.inter(color: subtitleColor),
                    ),
                    TextButton(
                      onPressed: () => context.go('/login'),
                      child: Text(
                        l10n.t('login'),
                        style: GoogleFonts.inter(
                          color: const Color(0xFF2563EB),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required bool isDark,
    TextInputType? keyboardType,
    bool obscureText = false,
    Widget? suffixIcon,
    String? Function(String?)? validator,
  }) {
    final bgColor =
        isDark ? Colors.white.withOpacity(0.05) : const Color(0xFFF1F5F9);
    final textColor = isDark ? Colors.white : const Color(0xFF1E293B);
    final hintColor = isDark ? Colors.white38 : const Color(0xFF94A3B8);

    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscureText,
      style: GoogleFonts.inter(color: textColor),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.inter(color: hintColor),
        prefixIcon: Icon(icon, color: hintColor),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: bgColor,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF2563EB), width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.red, width: 1),
        ),
      ),
      validator: validator,
    );
  }

  Future<void> _handleSignup(String selectedLocale) async {
    if (_formKey.currentState?.validate() ?? false) {
      final l10n = context.l10n;
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });

      try {
        final notifier = ref.read(appStateProvider.notifier);
        if (_isAppleSignIn) {
          await notifier.registerSocialAccount(
            email: _appleEmail,
            hotelName: _hotelNameController.text.trim(),
            languageCode: selectedLocale,
          );
        } else {
          await notifier.register(
            email: _emailController.text.trim(),
            password: _passwordController.text,
            hotelName: _hotelNameController.text.trim(),
            languageCode: selectedLocale,
          );
        }

        if (!ref.read(appStateProvider).isAuthenticated) {
          throw StateError('Signup completed without a session');
        }

        if (mounted) {
          context.go('/dashboard');
        }
      } catch (e) {
        debugPrint('Signup failed: $e');
        if (mounted) {
          final message = l10n.t('secSignupFailed');
          setState(() => _errorMessage = message);
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(content: Text(message)),
          );
        }
      } finally {
        if (mounted) {
          setState(() => _isLoading = false);
        }
      }
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _hotelNameController.dispose();
    super.dispose();
  }
}
