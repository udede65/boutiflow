import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'boutiflow_service.dart';
import 'backup_service.dart';
import 'cloud_sync_service.dart';
import 'supabase_auth_service.dart';

import '../providers/database_provider.dart';
import '../core/models/entities.dart' as entities;
import '../state/app_state.dart';
import '../features/finance/finance_calculations.dart';

final boutiFlowServiceProvider = Provider<BoutiFlowService>((ref) {
  final db = ref.watch(databaseProvider);
  return BoutiFlowService(db);
});

final supabaseAuthServiceProvider = Provider<SupabaseAuthService>((ref) {
  return SupabaseAuthService();
});

final backupServiceProvider = Provider<BackupService>((ref) {
  final boutiFlowService = ref.watch(boutiFlowServiceProvider);
  return BackupService(boutiFlowService);
});

final cloudSyncServiceProvider = Provider<CloudSyncService>((ref) {
  final boutiFlowService = ref.watch(boutiFlowServiceProvider);
  return CloudSyncService(boutiFlowService);
});

final roomTypesProvider = FutureProvider<List<entities.RoomType>>((ref) async {
  final service = ref.watch(boutiFlowServiceProvider);
  return service.fetchRoomTypes();
});

final reportsProvider = FutureProvider.family<entities.ReportSummary, FinanceDateRange>((ref, range) async {
  final user = ref.watch(appStateProvider).user;
  if (user == null) {
    return entities.ReportSummary(
      totalBookings: 0,
      totalRevenue: 0,
      occupancySeries: [],
      topGuests: [],
      monthlyRevenue: {},
      bookingSources: {},
      revenueByRoomType: {},
      averageLengthOfStay: 0.0,
      adr: 0.0,
      revPar: 0.0,
      repeatGuestRatio: 0.0,
      channelRevenue: {},
      roomServiceTotal: 0.0,
      topSellingItems: {},
      housekeepingStatusCounts: {},
      messagesSentCount: 0,
      distanceTraveledTotal: 0.0,
      fuelLevelReturnDistribution: {},
    );
  }
  final service = ref.watch(boutiFlowServiceProvider);
  return service.fetchReports(user.hotelId, range: range);
});

final bookingChannelsProvider = FutureProvider<List<entities.BookingChannel>>((ref) async {
  return [
    const entities.BookingChannel(id: 'direct', name: 'Direct', isDefault: true),
    const entities.BookingChannel(id: 'airbnb', name: 'Airbnb', isDefault: true),
    const entities.BookingChannel(id: 'booking_com', name: 'Booking.com', isDefault: true),
    const entities.BookingChannel(id: 'expedia', name: 'Expedia', isDefault: true),
  ];
});
