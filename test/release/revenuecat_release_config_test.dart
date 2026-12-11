import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('RevenueCat release configuration uses the iOS production surface', () {
    final service =
        File('lib/services/revenuecat_service.dart').readAsStringSync();
    final webhook = File('supabase/functions/revenuecat-webhook/index.ts')
        .readAsStringSync();

    expect(service, contains("defaultValue: 'appl_"));
    expect(service, isNot(contains("defaultValue: 'test_")));
    expect(service, contains("defaultValue: 'Boutiflow Premium'"));
    expect(webhook, contains("'boutiflow_premium_monthly'"));
    expect(webhook, contains("'boutiflow_premium_yearly'"));
  });
}
