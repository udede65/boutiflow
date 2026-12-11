import 'package:shared_preferences/shared_preferences.dart';

/// Contextual paywall moments. The paywall is no longer shown right after the
/// intro tour; instead it appears once the user has experienced the value
/// (first booking saved) or when a free-plan limit is reached.
class PaywallTriggers {
  const PaywallTriggers._();

  static const firstBookingShownKey = 'paywall_after_first_booking_shown';

  /// Returns true exactly once for a free user who just saved their first
  /// booking, and remembers that the paywall was offered.
  static Future<bool> consumeFirstBookingPaywall({
    required bool isPremium,
    required bool isFirstBooking,
    SharedPreferences? preferences,
  }) async {
    if (isPremium || !isFirstBooking) return false;
    final prefs = preferences ?? await SharedPreferences.getInstance();
    if (prefs.getBool(firstBookingShownKey) ?? false) return false;
    await prefs.setBool(firstBookingShownKey, true);
    return true;
  }
}
