import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models/entities.dart';
import '../core/services/plan_limits.dart';
import '../state/app_state.dart';
import 'cloud_sync_service.dart';
import 'providers.dart';
import 'revenuecat_service.dart';

Future<void> syncPremiumCloudData(Ref ref) async {
  await _syncPremiumCloudData(
    read: (provider) => ref.read(provider),
  );
}

Future<void> syncPremiumCloudDataFromWidgetRef(WidgetRef ref) async {
  await _syncPremiumCloudData(
    read: (provider) => ref.read(provider),
  );
}

Future<void> _syncPremiumCloudData({
  required dynamic Function(dynamic provider) read,
}) async {
  final appState = read(appStateProvider) as AppState;
  final user = appState.user;
  if (user == null || user.hotelId.trim().isEmpty) return;

  try {
    var hasPremiumAccess = PlanLimits.isPremium(user.plan);
    if (!hasPremiumAccess) {
      final revenuecat = read(revenuecatServiceProvider) as RevenueCatService;
      await revenuecat.identify(user.hotelId);
      // Only a verified RevenueCat entitlement unlocks paid sync; the cached
      // local flag is not proof of purchase.
      hasPremiumAccess = await revenuecat.fetchProAccess() == true;
      if (hasPremiumAccess) {
        (read(appStateProvider.notifier) as AppStateNotifier)
            .upgradePlan(PlanType.premium);
      }
    }

    if (!hasPremiumAccess) return;

    final cloudSync = read(cloudSyncServiceProvider) as CloudSyncService;
    final result = await cloudSync.syncNow(user.hotelId);
    if (!result.success) {
      debugPrint('Premium cloud autosync failed: ${result.error}');
    }
  } catch (e) {
    debugPrint('Premium cloud autosync error: $e');
  }
}
