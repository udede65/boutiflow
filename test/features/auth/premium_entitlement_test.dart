import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/features/auth/premium_entitlement.dart';
import 'package:roompilot_flutter/services/revenuecat_service.dart';

void main() {
  test('verified active entitlement grants premium', () async {
    final rc = _FakeRevenueCat(fetchResult: true);
    expect(await verifyPremiumEntitlement(rc), isTrue);
    expect(rc.restoreCalls, 0);
  });

  test('unverifiable RevenueCat result (null) does not grant premium', () async {
    final rc = _FakeRevenueCat(fetchResult: null);
    expect(await verifyPremiumEntitlement(rc), isFalse);
  });

  test('lapsed entitlement does not grant premium', () async {
    final rc = _FakeRevenueCat(fetchResult: false);
    expect(
      await verifyPremiumEntitlement(rc, restoreReceipts: true),
      isFalse,
    );
    expect(rc.restoreCalls, 1);
  });

  test('receipt restore with premium grants access', () async {
    final rc = _FakeRevenueCat(
      fetchResult: false,
      restoreResult: const RestoreResult(success: true, hasPro: true),
    );
    expect(await verifyPremiumEntitlement(rc, restoreReceipts: true), isTrue);
  });

  test('failed restore falls back to a direct entitlement check', () async {
    final rc = _FakeRevenueCat(
      fetchResult: true,
      restoreResult: const RestoreResult(success: false, hasPro: true),
    );
    expect(await verifyPremiumEntitlement(rc, restoreReceipts: true), isTrue);

    final throwing = _FakeRevenueCat(fetchResult: false, restoreThrows: true);
    expect(
      await verifyPremiumEntitlement(throwing, restoreReceipts: true),
      isFalse,
    );
  });

  test('a stale local pro flag alone is never enough', () async {
    // hasProAccess() would fall back to a cached local flag; the gate must
    // not use it.
    final rc = _FakeRevenueCat(fetchResult: null, cachedLocalFlag: true);
    expect(await verifyPremiumEntitlement(rc), isFalse);
  });
}

class _FakeRevenueCat extends RevenueCatService {
  _FakeRevenueCat({
    required this.fetchResult,
    this.restoreResult = const RestoreResult(success: true, hasPro: false),
    this.restoreThrows = false,
    this.cachedLocalFlag = false,
  });

  final bool? fetchResult;
  final RestoreResult restoreResult;
  final bool restoreThrows;
  final bool cachedLocalFlag;
  int restoreCalls = 0;

  @override
  Future<bool?> fetchProAccess() async => fetchResult;

  @override
  Future<bool> hasProAccess() async => fetchResult ?? cachedLocalFlag;

  @override
  Future<RestoreResult> restorePurchases() async {
    restoreCalls++;
    if (restoreThrows) throw Exception('store unavailable');
    return restoreResult;
  }
}
