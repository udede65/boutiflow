import 'dart:math';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:drift/drift.dart';
import '../../../../data/database.dart' hide RoomType;
import '../models/room_model.dart';
import 'package:flutter/foundation.dart';

/// Repository for managing rooms/units in Supabase with local Drift fallback.
class RoomRepository {
  final SupabaseClient _client;
  final AppDatabase? _db;

  RoomRepository(this._client, [this._db]);

  static const String _tableName = 'rooms';

  /// Get all rooms for the current user
  Future<List<RoomModel>> getRooms() async {
    final userId = _client.auth.currentUser?.id;
    // Users without a cloud session (e.g. not signed in with Apple) still
    // have their rooms in the local database.
    if (userId == null) return _localRooms('');

    try {
      final response = await _client
          .from(_tableName)
          .select()
          .eq('user_id', userId)
          .order('name')
          .timeout(const Duration(seconds: 4));

      final rooms = (response as List)
          .map((json) => RoomModel.fromJson(json))
          .toList();

      if (_db != null) {
        final hotel = await (_db!.select(_db!.hotels)..limit(1)).getSingleOrNull();
        final hotelId = hotel?.id ?? '';
        if (hotelId.isNotEmpty) {
          for (final room in rooms) {
            try {
              await _db!.into(_db!.rooms).insertOnConflictUpdate(
                RoomsCompanion.insert(
                  id: room.id,
                  hotelId: hotelId,
                  name: room.name,
                  capacity: const Value(2),
                  status: Value(room.cleaningStatus == CleaningStatus.clean ? 'clean' : 'dirty'),
                  updatedAt: Value(DateTime.now()),
                ),
              );
            } catch (e) {
              debugPrint('Local room cache error: $e');
            }
          }
        }
      }

      return rooms;
    } catch (e) {
      debugPrint('Supabase getRooms offline fallback: $e');
      if (_db != null) return _localRooms(userId);
      rethrow;
    }
  }

  Future<List<RoomModel>> _localRooms(String userId) async {
    if (_db == null) return [];
    final localRooms = await _db.select(_db.rooms).get();
    return localRooms.map((r) => RoomModel(
      id: r.id,
      userId: userId,
      name: r.name,
      type: RoomType.room,
      defaultPrice: 0.0,
      colorCode: '#3B82F6',
      cleaningStatus: r.status == 'clean' ? CleaningStatus.clean : CleaningStatus.dirty,
    )).toList();
  }

  /// Get a single room by ID
  Future<RoomModel?> getRoomById(String roomId) async {
    try {
      final response = await _client
          .from(_tableName)
          .select()
          .eq('id', roomId)
          .maybeSingle()
          .timeout(const Duration(seconds: 4));

      if (response == null) return null;
      return RoomModel.fromJson(response);
    } catch (e) {
      debugPrint('Supabase getRoomById offline fallback: $e');
      if (_db != null) {
        final r = await (_db!.select(_db!.rooms)..where((t) => t.id.equals(roomId))).getSingleOrNull();
        if (r == null) return null;
        final userId = _client.auth.currentUser?.id ?? '';
        return RoomModel(
          id: r.id,
          userId: userId,
          name: r.name,
          type: RoomType.room,
          defaultPrice: 0.0,
          colorCode: '#3B82F6',
          cleaningStatus: r.status == 'clean' ? CleaningStatus.clean : CleaningStatus.dirty,
        );
      }
      rethrow;
    }
  }

  /// Add a new room
  Future<RoomModel> addRoom(RoomModel room) async {
    final userId = _client.auth.currentUser?.id;
    final generatedId = room.id.isEmpty ? _generateUuid() : room.id;
    final now = DateTime.now().toUtc().toIso8601String();

    if (_db != null) {
      final hotel = await (_db!.select(_db!.hotels)..limit(1)).getSingleOrNull();
      final hotelId = hotel?.id ?? '';
      await _db!.into(_db!.rooms).insertOnConflictUpdate(
        RoomsCompanion.insert(
          id: generatedId,
          hotelId: hotelId,
          name: room.name,
          capacity: const Value(2),
          status: Value(room.cleaningStatus == CleaningStatus.clean ? 'clean' : 'dirty'),
          updatedAt: Value(DateTime.now()),
        ),
      );
    }

    try {
      String? hotelId;
      if (userId != null) {
        final hotelRow = await _client
            .from('hotels')
            .select('id')
            .eq('user_id', userId)
            .maybeSingle()
            .timeout(const Duration(seconds: 4));
        hotelId = hotelRow?['id'] as String?;
      }

      final payload = <String, dynamic>{
        'id': generatedId,
        'name': room.name,
        'status': room.cleaningStatus == CleaningStatus.clean ? 'clean' : 'dirty',
        'color_code': room.colorCode,
        'type': room.type.name,
        'default_price': room.defaultPrice,
        'created_at': now,
        'updated_at': now,
        if (userId != null) 'user_id': userId,
        if (hotelId != null) 'hotel_id': hotelId,
      };

      final response = await _client
          .from(_tableName)
          .insert(payload)
          .select()
          .single()
          .timeout(const Duration(seconds: 4));

      return RoomModel.fromJson(response);
    } catch (e) {
      debugPrint('Supabase addRoom error, saved locally: $e');
      return RoomModel(
        id: generatedId,
        userId: userId ?? '',
        name: room.name,
        type: room.type,
        defaultPrice: room.defaultPrice,
        colorCode: room.colorCode,
        cleaningStatus: room.cleaningStatus,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
    }
  }

  /// Update a room
  Future<RoomModel> updateRoom(RoomModel room) async {
    if (_db != null) {
      await (_db!.update(_db!.rooms)..where((t) => t.id.equals(room.id))).write(
        RoomsCompanion(
          name: Value(room.name),
          status: Value(room.cleaningStatus == CleaningStatus.clean ? 'clean' : 'dirty'),
          updatedAt: Value(DateTime.now()),
        ),
      );
    }

    try {
      final response = await _client
          .from(_tableName)
          .update(room.toJson())
          .eq('id', room.id)
          .select()
          .single()
          .timeout(const Duration(seconds: 4));

      return RoomModel.fromJson(response);
    } catch (e) {
      debugPrint('Supabase updateRoom error, updated locally: $e');
      return room;
    }
  }

  /// Update cleaning status
  Future<RoomModel> updateCleaningStatus(String roomId, CleaningStatus status) async {
    if (_db != null) {
      await (_db!.update(_db!.rooms)..where((t) => t.id.equals(roomId))).write(
        RoomsCompanion(
          status: Value(status == CleaningStatus.clean ? 'clean' : 'dirty'),
          updatedAt: Value(DateTime.now()),
        ),
      );
    }

    try {
      final response = await _client
          .from(_tableName)
          .update({
            'cleaning_status': status.name,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', roomId)
          .select()
          .single()
          .timeout(const Duration(seconds: 4));

      return RoomModel.fromJson(response);
    } catch (e) {
      debugPrint('Supabase updateCleaningStatus error, updated locally: $e');
      final userId = _client.auth.currentUser?.id ?? '';
      if (_db != null) {
        final r = await (_db!.select(_db!.rooms)..where((t) => t.id.equals(roomId))).getSingleOrNull();
        if (r != null) {
          return RoomModel(
            id: r.id,
            userId: userId,
            name: r.name,
            type: RoomType.room,
            defaultPrice: 0.0,
            colorCode: '#3B82F6',
            cleaningStatus: status,
          );
        }
      }
      return RoomModel(
        id: roomId,
        userId: userId,
        name: '',
        type: RoomType.room,
        defaultPrice: 0.0,
        colorCode: '#3B82F6',
        cleaningStatus: status,
      );
    }
  }

  /// Delete a room
  Future<void> deleteRoom(String roomId) async {
    if (_db != null) {
      await (_db!.delete(_db!.rooms)..where((t) => t.id.equals(roomId))).go();
    }

    try {
      await _client
          .from(_tableName)
          .delete()
          .eq('id', roomId)
          .timeout(const Duration(seconds: 4));
    } catch (e) {
      debugPrint('Supabase deleteRoom error, deleted locally: $e');
    }
  }

  /// Generate a UUID v4 without external dependencies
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
