import 'dart:math';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/models/entities.dart' as entities;
import '../../../../providers/booking_providers.dart' show guestsProvider;
import '../../../../providers/repository_providers.dart';
import '../../../../services/cloud_sync_triggers.dart';
import '../../../../services/providers.dart';
import '../../../../state/app_state.dart';
import '../../data/models/guest_model.dart';

part 'guest_providers.g.dart';

/// Provider for guest list (read-only)
@riverpod
Future<List<GuestModel>> guestList(Ref ref) async {
  final user = ref.watch(appStateProvider).user;
  if (user == null) return [];

  final userId = ref.watch(supabaseClientProvider).auth.currentUser?.id ?? '';
  final service = ref.watch(boutiFlowServiceProvider);
  final localGuests = await service.fetchGuests(user.hotelId);

  return localGuests
      .map((g) => GuestModel(
            id: g.id,
            userId: userId,
            fullName: g.name,
            phone: g.phone,
            nationalId: g.identityNo,
            nationality: 'TR',
            languageCode: g.languageCode,
            isBlacklisted: g.isBanned,
            email: g.email,
            notes: g.notes,
            birthDate: g.birthDate,
            gender: g.gender,
          ))
      .toList();
}

/// Provider for searching guests
@riverpod
Future<List<GuestModel>> guestSearch(Ref ref, String query) async {
  if (query.isEmpty) return [];
  final user = ref.watch(appStateProvider).user;
  if (user == null) return [];

  final userId = ref.watch(supabaseClientProvider).auth.currentUser?.id ?? '';
  final service = ref.watch(boutiFlowServiceProvider);
  final localGuests = await service.fetchGuests(user.hotelId);
  final queryLower = query.toLowerCase();

  return localGuests
      .where((g) =>
          g.name.toLowerCase().contains(queryLower) ||
          (g.phone?.toLowerCase().contains(queryLower) ?? false) ||
          (g.email?.toLowerCase().contains(queryLower) ?? false))
      .map((g) => GuestModel(
            id: g.id,
            userId: userId,
            fullName: g.name,
            phone: g.phone,
            nationalId: g.identityNo,
            nationality: 'TR',
            languageCode: g.languageCode,
            isBlacklisted: g.isBanned,
            email: g.email,
            notes: g.notes,
            birthDate: g.birthDate,
            gender: g.gender,
          ))
      .toList();
}

/// Provider for a single guest by ID
@riverpod
Future<GuestModel?> guestById(Ref ref, String guestId) async {
  final user = ref.watch(appStateProvider).user;
  if (user == null) return null;

  final userId = ref.watch(supabaseClientProvider).auth.currentUser?.id ?? '';
  final service = ref.watch(boutiFlowServiceProvider);
  final localGuests = await service.fetchGuests(user.hotelId);
  try {
    final g = localGuests.firstWhere((g) => g.id == guestId);
    return GuestModel(
      id: g.id,
      userId: userId,
      fullName: g.name,
      phone: g.phone,
      nationalId: g.identityNo,
      nationality: 'TR',
      languageCode: g.languageCode,
      isBlacklisted: g.isBanned,
      email: g.email,
      notes: g.notes,
      birthDate: g.birthDate,
      gender: g.gender,
    );
  } catch (_) {
    return null;
  }
}

/// Guest controller for mutations (add, update, delete)
@Riverpod(keepAlive: true)
class GuestController extends _$GuestController {
  @override
  FutureOr<void> build() {
    // Initial state is void
  }

  /// Add a new guest
  Future<GuestModel?> addGuest({
    required String fullName,
    String? phone,
    String? nationalId,
    String? nationality,
    String? languageCode,
    String? email,
    String? notes,
    DateTime? birthDate,
    String? gender,
  }) async {
    final user = ref.read(appStateProvider).user;
    if (user == null) {
      throw Exception('User not authenticated');
    }

    final userId = ref.read(supabaseClientProvider).auth.currentUser?.id ?? '';
    final newId = _generateUuid();
    final service = ref.read(boutiFlowServiceProvider);

    await service.createGuest(
      hotelId: user.hotelId,
      id: newId,
      name: fullName,
      languageCode: languageCode ?? 'tr',
      email: email,
      phone: phone,
      notes: notes,
      identityNo: nationalId,
      birthDate: birthDate,
      gender: gender,
    );

    // Invalidate local providers
    ref.invalidate(guestListProvider);
    ref.invalidate(guestsProvider);

    // Sync in background if premium
    syncPremiumCloudData(ref);

    return GuestModel(
      id: newId,
      userId: userId,
      fullName: fullName,
      phone: phone,
      nationalId: nationalId,
      nationality: nationality ?? 'TR',
      languageCode: languageCode ?? 'tr',
      email: email,
      notes: notes,
      birthDate: birthDate,
      gender: gender,
    );
  }

  /// Update an existing guest
  Future<GuestModel> updateGuest(GuestModel guest) async {
    final service = ref.read(boutiFlowServiceProvider);

    final localGuest = entities.Guest(
      id: guest.id,
      name: guest.fullName,
      languageCode: guest.languageCode,
      email: guest.email,
      phone: guest.phone,
      isBanned: guest.isBlacklisted,
      notes: guest.notes,
      identityNo: guest.nationalId,
      birthDate: guest.birthDate,
      gender: guest.gender,
    );

    await service.updateGuest(localGuest);

    ref.invalidate(guestListProvider);
    ref.invalidate(guestByIdProvider(guest.id));
    ref.invalidate(guestsProvider);

    // Sync in background if premium
    syncPremiumCloudData(ref);

    return guest;
  }

  /// Toggle blacklist status
  Future<void> toggleBlacklist(String guestId, bool isBlacklisted) async {
    final service = ref.read(boutiFlowServiceProvider);

    final user = ref.read(appStateProvider).user;
    if (user == null) return;

    final localGuests = await service.fetchGuests(user.hotelId);
    final g = localGuests.firstWhere((g) => g.id == guestId);

    final updatedGuest = g.copyWith(isBanned: isBlacklisted);
    await service.updateGuest(updatedGuest);

    ref.invalidate(guestListProvider);
    ref.invalidate(guestByIdProvider(guestId));
    ref.invalidate(guestsProvider);

    // Sync in background if premium
    syncPremiumCloudData(ref);
  }

  /// Delete a guest
  Future<void> deleteGuest(String guestId) async {
    final service = ref.read(boutiFlowServiceProvider);
    await service.deleteGuest(guestId);

    ref.invalidate(guestListProvider);
    ref.invalidate(guestsProvider);

    // Sync in background if premium
    syncPremiumCloudData(ref);
  }

  /// Generate a UUID v4
  String _generateUuid() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    bytes[6] = (bytes[6] & 0x0F) | 0x40;
    bytes[8] = (bytes[8] & 0x3F) | 0x80;
    String hex(int n) => n.toRadixString(16).padLeft(2, '0');
    return '${hex(bytes[0])}${hex(bytes[1])}${hex(bytes[2])}${hex(bytes[3])}-'
        '${hex(bytes[4])}${hex(bytes[5])}-'
        '${hex(bytes[6])}${hex(bytes[7])}-'
        '${hex(bytes[8])}${hex(bytes[9])}-'
        '${hex(bytes[10])}${hex(bytes[11])}${hex(bytes[12])}${hex(bytes[13])}${hex(bytes[14])}${hex(bytes[15])}';
  }
}
