import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:drift/drift.dart';
import '../../../../data/database.dart';
import '../../../../services/booking_deletion_store.dart';
import '../../../../services/cloud_sync_service.dart'
    show cloudWallClockToString, parseCloudWallClock;
import '../models/booking_model.dart';
import 'package:flutter/foundation.dart';

/// Repository for managing bookings in Supabase with local Drift fallback.
class BookingRepository {
  final SupabaseClient _client;
  final AppDatabase? _db;

  BookingRepository(this._client, [this._db]);

  static const String _tableName = 'bookings';

  /// Cloud rows store the local wall clock as UTC ("local wall clock stored
  /// as UTC" convention); read them back without a timezone shift.
  static BookingModel _fromCloud(Map<String, dynamic> json) {
    final model = BookingModel.fromJson(json);
    return model.copyWith(
      checkIn: parseCloudWallClock(json['check_in']),
      checkOut: parseCloudWallClock(json['check_out']),
    );
  }

  static Map<String, dynamic> _toCloud(BookingModel booking) {
    return booking.toJson()
      ..['check_in'] = cloudWallClockToString(booking.checkIn)
      ..['check_out'] = cloudWallClockToString(booking.checkOut);
  }

  /// Get all bookings for the current user
  Future<List<BookingModel>> getBookings() async {
    final userId = _client.auth.currentUser?.id;
    // Without a cloud session the local database is the source of truth.
    if (userId == null) return _localBookings('');

    try {
      final response = await _client
          .from(_tableName)
          .select()
          .eq('user_id', userId)
          .order('check_in', ascending: false)
          .timeout(const Duration(seconds: 4));

      final deleted = _db == null
          ? <String>{}
          : await BookingDeletionStore(_db).deletedIds();
      final bookings = (response as List)
          .where((json) => !deleted.contains(json['id']))
          .map((json) => _fromCloud(json))
          .toList();

      if (_db != null) {
        await _db.transaction(() async {
          final freshDeleted = await BookingDeletionStore(_db).deletedIds();
          final hotel = await (_db.select(_db.hotels)..limit(1)).getSingleOrNull();
          final hotelId = hotel?.id ?? '';
          if (hotelId.isNotEmpty) {
            for (final booking in bookings) {
              if (freshDeleted.contains(booking.id)) continue;
              try {
                await _db.into(_db.bookings).insertOnConflictUpdate(
                  BookingsCompanion.insert(
                    id: booking.id,
                    hotelId: hotelId,
                    roomId: booking.roomId,
                    guestId: booking.guestId,
                    checkIn: booking.checkIn,
                    checkOut: booking.checkOut,
                    priceTotal: Value(booking.totalPrice),
                    status: Value(booking.status.name),
                    updatedAt: Value(DateTime.now()),
                  ),
                );
              } catch (e) {
                debugPrint('Local booking cache error: $e');
              }
            }
          }
        });
      }

      return bookings;
    } catch (e) {
      debugPrint('Supabase getBookings offline fallback: $e');
      if (_db != null) return _localBookings(userId);
      rethrow;
    }
  }

  Future<List<BookingModel>> _localBookings(String userId) async {
    if (_db == null) return [];
    final localBookings = await _db.select(_db.bookings).get();
    return localBookings.map((b) => BookingModel(
      id: b.id,
      userId: userId,
      roomId: b.roomId,
      guestId: b.guestId,
      checkIn: b.checkIn,
      checkOut: b.checkOut,
      totalPrice: b.priceTotal ?? 0.0,
      status: BookingStatus.values.firstWhere(
        (s) => s.name == b.status,
        orElse: () => BookingStatus.confirmed,
      ),
      source: b.source,
    )).toList();
  }

  /// Get bookings for a date range (for calendar view)
  Future<List<BookingModel>> getBookingsInRange(DateTime start, DateTime end) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return [];

    try {
      final response = await _client
          .from(_tableName)
          .select()
          .eq('user_id', userId)
          .gte('check_out', cloudWallClockToString(start)!)
          .lte('check_in', cloudWallClockToString(end)!)
          .order('check_in')
          .timeout(const Duration(seconds: 4));

      return (response as List)
          .map((json) => _fromCloud(json))
          .toList();
    } catch (e) {
      debugPrint('Supabase getBookingsInRange offline fallback: $e');
      if (_db != null) {
        final localBookings = await (_db!.select(_db!.bookings)
              ..where((t) =>
                  t.checkOut.isBiggerOrEqualValue(start) &
                  t.checkIn.isSmallerOrEqualValue(end)))
            .get();
        return localBookings.map((b) => BookingModel(
          id: b.id,
          userId: userId,
          roomId: b.roomId,
          guestId: b.guestId,
          checkIn: b.checkIn,
          checkOut: b.checkOut,
          totalPrice: b.priceTotal ?? 0.0,
          status: BookingStatus.values.firstWhere(
            (s) => s.name == b.status,
            orElse: () => BookingStatus.confirmed,
          ),
          source: b.source,
        )).toList();
      }
      rethrow;
    }
  }

  /// Get bookings for a specific room
  Future<List<BookingModel>> getBookingsByRoom(String roomId) async {
    try {
      final response = await _client
          .from(_tableName)
          .select()
          .eq('room_id', roomId)
          .order('check_in', ascending: false)
          .timeout(const Duration(seconds: 4));

      return (response as List)
          .map((json) => _fromCloud(json))
          .toList();
    } catch (e) {
      debugPrint('Supabase getBookingsByRoom offline fallback: $e');
      final userId = _client.auth.currentUser?.id ?? '';
      if (_db != null) {
        final localBookings = await (_db!.select(_db!.bookings)
              ..where((t) => t.roomId.equals(roomId))
              ..orderBy([(t) => OrderingTerm.desc(t.checkIn)]))
            .get();
        return localBookings.map((b) => BookingModel(
          id: b.id,
          userId: userId,
          roomId: b.roomId,
          guestId: b.guestId,
          checkIn: b.checkIn,
          checkOut: b.checkOut,
          totalPrice: b.priceTotal ?? 0.0,
          status: BookingStatus.values.firstWhere(
            (s) => s.name == b.status,
            orElse: () => BookingStatus.confirmed,
          ),
          source: b.source,
        )).toList();
      }
      rethrow;
    }
  }

  /// Get a single booking by ID
  Future<BookingModel?> getBookingById(String bookingId) async {
    try {
      final response = await _client
          .from(_tableName)
          .select()
          .eq('id', bookingId)
          .maybeSingle()
          .timeout(const Duration(seconds: 4));

      if (response == null) return null;
      return _fromCloud(response);
    } catch (e) {
      debugPrint('Supabase getBookingById offline fallback: $e');
      if (_db != null) {
        final b = await (_db!.select(_db!.bookings)..where((t) => t.id.equals(bookingId))).getSingleOrNull();
        if (b == null) return null;
        final userId = _client.auth.currentUser?.id ?? '';
        return BookingModel(
          id: b.id,
          userId: userId,
          roomId: b.roomId,
          guestId: b.guestId,
          checkIn: b.checkIn,
          checkOut: b.checkOut,
          totalPrice: b.priceTotal ?? 0.0,
          status: BookingStatus.values.firstWhere(
            (s) => s.name == b.status,
            orElse: () => BookingStatus.confirmed,
          ),
          source: b.source,
        );
      }
      rethrow;
    }
  }

  /// Add a new booking
  Future<BookingModel> addBooking(BookingModel booking) async {
    if (_db != null) {
      final hotel = await (_db!.select(_db!.hotels)..limit(1)).getSingleOrNull();
      final hotelId = hotel?.id ?? '';
      await _db!.into(_db!.bookings).insertOnConflictUpdate(
        BookingsCompanion.insert(
          id: booking.id.isEmpty ? _client.auth.currentUser?.id ?? '' : booking.id,
          hotelId: hotelId,
          roomId: booking.roomId,
          guestId: booking.guestId,
          checkIn: booking.checkIn,
          checkOut: booking.checkOut,
          priceTotal: Value(booking.totalPrice),
          status: Value(booking.status.name),
          updatedAt: Value(DateTime.now()),
        ),
      );
    }

    try {
      final response = await _client
          .from(_tableName)
          .insert(_toCloud(booking))
          .select()
          .single()
          .timeout(const Duration(seconds: 4));

      return _fromCloud(response);
    } catch (e) {
      debugPrint('Supabase addBooking error, saved locally: $e');
      return booking;
    }
  }

  /// Update a booking
  Future<BookingModel> updateBooking(BookingModel booking) async {
    if (_db != null) {
      await (_db!.update(_db!.bookings)..where((t) => t.id.equals(booking.id))).write(
        BookingsCompanion(
          roomId: Value(booking.roomId),
          guestId: Value(booking.guestId),
          checkIn: Value(booking.checkIn),
          checkOut: Value(booking.checkOut),
          priceTotal: Value(booking.totalPrice),
          status: Value(booking.status.name),
          updatedAt: Value(DateTime.now()),
        ),
      );
    }

    try {
      final response = await _client
          .from(_tableName)
          .update(_toCloud(booking))
          .eq('id', booking.id)
          .select()
          .single()
          .timeout(const Duration(seconds: 4));

      return _fromCloud(response);
    } catch (e) {
      debugPrint('Supabase updateBooking error, updated locally: $e');
      return booking;
    }
  }

  /// Update booking status (check-in, check-out, cancel)
  Future<BookingModel> updateStatus(String bookingId, BookingStatus status) async {
    if (_db != null) {
      await (_db!.update(_db!.bookings)..where((t) => t.id.equals(bookingId))).write(
        BookingsCompanion(
          status: Value(status.name),
          updatedAt: Value(DateTime.now()),
        ),
      );
    }

    try {
      final response = await _client
          .from(_tableName)
          .update({
            'status': status.name,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', bookingId)
          .select()
          .single()
          .timeout(const Duration(seconds: 4));

      return _fromCloud(response);
    } catch (e) {
      debugPrint('Supabase updateStatus error, updated locally: $e');
      final userId = _client.auth.currentUser?.id ?? '';
      if (_db != null) {
        final b = await (_db!.select(_db!.bookings)..where((t) => t.id.equals(bookingId))).getSingleOrNull();
        if (b != null) {
          return BookingModel(
            id: b.id,
            userId: userId,
            roomId: b.roomId,
            guestId: b.guestId,
            checkIn: b.checkIn,
            checkOut: b.checkOut,
            totalPrice: b.priceTotal ?? 0.0,
            status: status,
            source: b.source,
          );
        }
      }
      return BookingModel(
        id: bookingId,
        userId: userId,
        roomId: '',
        guestId: '',
        checkIn: DateTime.now(),
        checkOut: DateTime.now(),
        totalPrice: 0.0,
        status: status,
      );
    }
  }

  /// Delete a booking
  Future<void> deleteBooking(String bookingId) async {
    if (_db != null) {
      await BookingDeletionStore(_db).deleteLocally(bookingId);
    }

    try {
      await _client
          .from(_tableName)
          .delete()
          .eq('id', bookingId)
          .timeout(const Duration(seconds: 4));
    } catch (e) {
      debugPrint('Supabase deleteBooking error, deleted locally: $e');
    }
  }

  /// Get today's check-ins
  Future<List<BookingModel>> getTodayCheckIns() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return [];

    try {
      final today = DateTime.now();
      final startOfDay = DateTime(today.year, today.month, today.day);
      final endOfDay = startOfDay.add(const Duration(days: 1));

      final response = await _client
          .from(_tableName)
          .select()
          .eq('user_id', userId)
          .gte('check_in', cloudWallClockToString(startOfDay)!)
          .lt('check_in', cloudWallClockToString(endOfDay)!)
          .order('check_in')
          .timeout(const Duration(seconds: 4));

      return (response as List)
          .map((json) => _fromCloud(json))
          .toList();
    } catch (e) {
      debugPrint('Supabase getTodayCheckIns offline fallback: $e');
      if (_db != null) {
        final today = DateTime.now();
        final startOfDay = DateTime(today.year, today.month, today.day);
        final endOfDay = startOfDay.add(const Duration(days: 1));

        final localBookings = await (_db!.select(_db!.bookings)
              ..where((t) =>
                  t.checkIn.isBiggerOrEqualValue(startOfDay) &
                  t.checkIn.isSmallerThanValue(endOfDay))
              ..orderBy([(t) => OrderingTerm.asc(t.checkIn)]))
            .get();

        return localBookings.map((b) => BookingModel(
          id: b.id,
          userId: userId,
          roomId: b.roomId,
          guestId: b.guestId,
          checkIn: b.checkIn,
          checkOut: b.checkOut,
          totalPrice: b.priceTotal ?? 0.0,
          status: BookingStatus.values.firstWhere(
            (s) => s.name == b.status,
            orElse: () => BookingStatus.confirmed,
          ),
          source: b.source,
        )).toList();
      }
      rethrow;
    }
  }

  /// Get today's check-outs
  Future<List<BookingModel>> getTodayCheckOuts() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return [];

    try {
      final today = DateTime.now();
      final startOfDay = DateTime(today.year, today.month, today.day);
      final endOfDay = startOfDay.add(const Duration(days: 1));

      final response = await _client
          .from(_tableName)
          .select()
          .eq('user_id', userId)
          .gte('check_out', cloudWallClockToString(startOfDay)!)
          .lt('check_out', cloudWallClockToString(endOfDay)!)
          .order('check_out')
          .timeout(const Duration(seconds: 4));

      return (response as List)
          .map((json) => _fromCloud(json))
          .toList();
    } catch (e) {
      debugPrint('Supabase getTodayCheckOuts offline fallback: $e');
      if (_db != null) {
        final today = DateTime.now();
        final startOfDay = DateTime(today.year, today.month, today.day);
        final endOfDay = startOfDay.add(const Duration(days: 1));

        final localBookings = await (_db!.select(_db!.bookings)
              ..where((t) =>
                  t.checkOut.isBiggerOrEqualValue(startOfDay) &
                  t.checkOut.isSmallerThanValue(endOfDay))
              ..orderBy([(t) => OrderingTerm.asc(t.checkOut)]))
            .get();

        return localBookings.map((b) => BookingModel(
          id: b.id,
          userId: userId,
          roomId: b.roomId,
          guestId: b.guestId,
          checkIn: b.checkIn,
          checkOut: b.checkOut,
          totalPrice: b.priceTotal ?? 0.0,
          status: BookingStatus.values.firstWhere(
            (s) => s.name == b.status,
            orElse: () => BookingStatus.confirmed,
          ),
          source: b.source,
        )).toList();
      }
      rethrow;
    }
  }
}
