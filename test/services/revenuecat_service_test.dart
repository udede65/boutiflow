import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:roompilot_flutter/services/revenuecat_service.dart';

void main() {
  test('premium access requires the configured entitlement to be active', () {
    final unrelated = _entitlement('Other Entitlement', isActive: true);
    final customerInfo = _customerInfo(
      all: {'Other Entitlement': unrelated},
      active: {'Other Entitlement': unrelated},
    );

    expect(
      hasActiveRevenueCatEntitlement(
        customerInfo,
        'Boutiflow Premium',
      ),
      isFalse,
    );
  });

  test('premium access accepts the configured active entitlement', () {
    final premium = _entitlement('Boutiflow Premium', isActive: true);
    final customerInfo = _customerInfo(
      all: {'Boutiflow Premium': premium},
      active: {'Boutiflow Premium': premium},
    );

    expect(
      hasActiveRevenueCatEntitlement(
        customerInfo,
        'Boutiflow Premium',
      ),
      isTrue,
    );
  });
}

EntitlementInfo _entitlement(String identifier, {required bool isActive}) {
  return EntitlementInfo(
    identifier,
    isActive,
    true,
    '2026-06-19T00:00:00Z',
    '2026-06-19T00:00:00Z',
    'boutiflow_premium_yearly',
    false,
  );
}

CustomerInfo _customerInfo({
  required Map<String, EntitlementInfo> all,
  required Map<String, EntitlementInfo> active,
}) {
  return CustomerInfo(
    EntitlementInfos(all, active),
    const {},
    const [],
    const [],
    const [],
    '2026-06-19T00:00:00Z',
    'hotel_1',
    const {},
    '2026-06-19T00:00:00Z',
  );
}
