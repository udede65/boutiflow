import '../../services/revenuecat_service.dart';

/// Returns true only when RevenueCat verifies an active premium entitlement
/// for the currently identified customer.
///
/// Paid features (e.g. full cloud restore) must be gated on this. Client-written
/// fields such as `public.users.plan` are informational and are never consulted.
///
/// [restoreReceipts] additionally runs a store receipt restore first (useful on
/// a fresh install, where RevenueCat may not yet know the purchase).
Future<bool> verifyPremiumEntitlement(
  RevenueCatService revenueCat, {
  bool restoreReceipts = false,
}) async {
  if (restoreReceipts) {
    try {
      final restored = await revenueCat.restorePurchases();
      if (restored.success && restored.hasPro) return true;
    } catch (_) {
      // Fall through to a direct entitlement check.
    }
  }
  try {
    return await revenueCat.fetchProAccess() == true;
  } catch (_) {
    return false;
  }
}
