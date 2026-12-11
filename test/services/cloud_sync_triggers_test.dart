import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/core/models/entities.dart';
import 'package:roompilot_flutter/services/boutiflow_service.dart';
import 'package:roompilot_flutter/services/cloud_sync_service.dart';
import 'package:roompilot_flutter/services/cloud_sync_triggers.dart';
import 'package:roompilot_flutter/services/providers.dart';
import 'package:roompilot_flutter/services/revenuecat_service.dart';
import 'package:roompilot_flutter/state/app_state.dart';

class _LocalService extends Fake implements BoutiFlowService {}

class _RecordingCloudSync extends CloudSyncService {
  _RecordingCloudSync({this.fail = false}) : super(_LocalService());

  final bool fail;
  final hotelIds = <String>[];

  @override
  Future<SyncResult> syncNow(String hotelId) async {
    hotelIds.add(hotelId);
    if (fail) throw StateError('Test sync failure');
    return SyncResult(success: true, pushedCount: 1, pulledCount: 0);
  }
}

class _FreeRevenueCat extends Fake implements RevenueCatService {
  @override
  Future<void> identify(String appUserId) async {}

  @override
  Future<bool> hasProAccess() async => true; // stale cached flag must be ignored

  @override
  Future<bool?> fetchProAccess() async => false;
}

class _TestAppState extends AppStateNotifier {
  _TestAppState(this.plan);
  final PlanType plan;

  @override
  AppState build() => AppState(
        isAuthenticated: true,
        user: UserProfile(
          hotelId: 'test-business',
          email: 'test@example.com',
          displayName: 'Test',
          hotelName: 'Test Business',
          languageCode: 'tr',
          currency: 'TRY',
          plan: plan,
        ),
      );
}

void main() {
  final syncTrigger = Provider<Future<void>>(
    (ref) => syncPremiumCloudData(ref),
  );

  test('premium provider trigger reaches the cloud sync service', () async {
    final cloud = _RecordingCloudSync();
    final container = ProviderContainer(overrides: [
      appStateProvider.overrideWith(() => _TestAppState(PlanType.premium)),
      cloudSyncServiceProvider.overrideWithValue(cloud),
    ]);
    addTearDown(container.dispose);

    await container.read(syncTrigger);

    expect(cloud.hotelIds, ['test-business']);
  });

  testWidgets('premium widget trigger reaches the cloud sync service',
      (tester) async {
    final cloud = _RecordingCloudSync();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        appStateProvider.overrideWith(() => _TestAppState(PlanType.premium)),
        cloudSyncServiceProvider.overrideWithValue(cloud),
      ],
      child: MaterialApp(home: Consumer(builder: (context, ref, child) {
        return TextButton(
          onPressed: () => syncPremiumCloudDataFromWidgetRef(ref),
          child: const Text('Sync'),
        );
      })),
    ));

    await tester.tap(find.text('Sync'));
    await tester.pump();

    expect(cloud.hotelIds, ['test-business']);
  });

  test('free users without an entitlement do not sync premium data', () async {
    final cloud = _RecordingCloudSync();
    final container = ProviderContainer(overrides: [
      appStateProvider.overrideWith(() => _TestAppState(PlanType.free)),
      cloudSyncServiceProvider.overrideWithValue(cloud),
      revenuecatServiceProvider.overrideWithValue(_FreeRevenueCat()),
    ]);
    addTearDown(container.dispose);

    await container.read(syncTrigger);

    expect(cloud.hotelIds, isEmpty);
  });

  test('background sync errors do not escape to the caller', () async {
    final cloud = _RecordingCloudSync(fail: true);
    final container = ProviderContainer(overrides: [
      appStateProvider.overrideWith(() => _TestAppState(PlanType.premium)),
      cloudSyncServiceProvider.overrideWithValue(cloud),
    ]);
    addTearDown(container.dispose);

    await expectLater(container.read(syncTrigger), completes);

    expect(cloud.hotelIds, ['test-business']);
  });
}
