import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';
import 'package:drift/drift.dart';
import 'boutiflow_service.dart';
import 'booking_deletion_store.dart';
import '../core/services/plan_limits.dart';
import '../data/database.dart';

enum CloudRestoreMode { fullData, profileOnly }

// ---------------------------------------------------------------------------
// Wall-clock date/time convention for the cloud tables.
//
// Booking check-in/check-out, payment/expense dates, guest birth dates and the
// created_at of message logs / guest documents are *local wall-clock* values.
// Historically they were uploaded as offset-less ISO strings into `timestamptz`
// columns, which Postgres interprets as UTC. To stay compatible with the data
// already stored (no migration needed) we keep that convention explicitly:
//   * write: the local wall-clock components, labelled as UTC;
//   * read: take the UTC components and rebuild a LOCAL DateTime with the
//     same year/month/day/hour/minute/second.
// This round-trips without shifting by the device's UTC offset.
//
// Real instants (hold_until, payment_due_at) are NOT covered by this and keep
// using toUtc()/toLocal().
// ---------------------------------------------------------------------------

/// Serializes a local wall-clock [value] using the cloud convention.
String? cloudWallClockToString(DateTime? value) {
  if (value == null) return null;
  final local = value.isUtc ? value.toLocal() : value;
  return DateTime.utc(
    local.year,
    local.month,
    local.day,
    local.hour,
    local.minute,
    local.second,
    local.millisecond,
    local.microsecond,
  ).toIso8601String();
}

/// Parses a cloud wall-clock value back into a local DateTime with the same
/// wall-clock components. Returns null for null/empty/invalid input.
DateTime? tryParseCloudWallClock(Object? raw) {
  if (raw == null) return null;
  final DateTime? parsed;
  if (raw is DateTime) {
    parsed = raw;
  } else {
    final text = raw.toString().trim();
    if (text.isEmpty) return null;
    parsed = DateTime.tryParse(text);
  }
  if (parsed == null) return null;
  // DateTime.parse yields a UTC value when the string carries an offset (the
  // normal case for timestamptz); without an offset it is already local.
  return DateTime(
    parsed.year,
    parsed.month,
    parsed.day,
    parsed.hour,
    parsed.minute,
    parsed.second,
    parsed.millisecond,
    parsed.microsecond,
  );
}

/// Like [tryParseCloudWallClock] but throws a [FormatException] on bad input.
DateTime parseCloudWallClock(Object? raw) {
  final parsed = tryParseCloudWallClock(raw);
  if (parsed == null) {
    throw FormatException('Invalid cloud date value', raw);
  }
  return parsed;
}

class CloudSyncService {
  final BoutiFlowService _localDb;
  static const String _lastSyncKey = 'last_sync_time';

  // Supabase credentials
  static const String _supabaseUrl = 'https://poggjnbcysagdumhszex.supabase.co';
  static const String _supabaseAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBvZ2dqbmJjeXNhZ2R1bWhzemV4Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzMyNTQ4MDEsImV4cCI6MjA4ODgzMDgwMX0.qH0Z0PWCIVI7nEyNjbX9XiAT6PVj47rW9_zH5zl8us4';

  static bool _initialized = false;

  final SupabaseClient? _clientOverride;

  CloudSyncService(this._localDb, {SupabaseClient? client})
      : _clientOverride = client;

  SupabaseClient get _client => _clientOverride ?? Supabase.instance.client;
  bool get _isReady => _initialized || _clientOverride != null;

  /// Initialize Supabase (call once at app startup)
  static Future<void> initialize() async {
    if (_initialized) return;
    try {
      await Supabase.initialize(
        url: _supabaseUrl,
        anonKey: _supabaseAnonKey,
      );
      _initialized = true;
      debugPrint('Supabase initialized successfully');
    } catch (e) {
      debugPrint('Supabase init error: $e');
    }
  }

  /// Get last sync timestamp
  Future<DateTime?> getLastSyncTime() async {
    final prefs = await SharedPreferences.getInstance();
    final timestamp = prefs.getInt(_lastSyncKey);
    if (timestamp == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(timestamp);
  }

  /// Full sync: push local changes, then pull remote changes
  Future<({DateTime? hold, DateTime? payment})> _readBookingDeadlines(
    Map<String, dynamic> row,
  ) async {
    if (row.containsKey('hold_until') && row.containsKey('payment_due_at')) {
      return (
        hold: DateTime.tryParse(row['hold_until'] as String? ?? '')?.toLocal(),
        payment: DateTime.tryParse(row['payment_due_at'] as String? ?? '')?.toLocal(),
      );
    }
    final db = _localDb.db;
    final local = await (db.select(db.bookings)
          ..where((table) => table.id.equals(row['id'] as String)))
        .getSingleOrNull();
    return (hold: local?.holdUntil, payment: local?.paymentDueAt);
  }

  Future<SyncResult> syncNow(String hotelId) async {
    if (!_isReady) {
      return SyncResult(success: false, error: 'Supabase not initialized');
    }

    try {
      final user = await _localDb.getLoggedInUser();
      if (user == null || !PlanLimits.isPremium(user.plan)) {
        // Return a successful but empty result for non-premium/free users to keep onboarding and offline flows silent and smooth.
        return SyncResult(success: true, pushedCount: 0, pulledCount: 0);
      }
      int pushed = 0;
      int pulled = 0;
      final deletionStore = BookingDeletionStore(_localDb.db);
      await deletionStore.applyRemoteDeletions(
        hotelId,
        deleteRemote: (bookingIds) async {
          await _client.from('payments').delete().inFilter('booking_id', bookingIds);
          await _client.from('bookings').delete()
              .eq('hotel_id', hotelId).inFilter('id', bookingIds);
        },
      );

      // ==========================================
      // PUSH FLOW (Local -> Cloud)
      // ==========================================

      // 0. Push hotel data to Supabase
      final hotelData = await _localDb.getHotel();
      if (hotelData != null && hotelData['name'] != null) {
        final currentUserId = _client.auth.currentUser?.id;
        await _client.from('hotels').upsert({
          'id': hotelId,
          'name': hotelData['name'],
          'currency': hotelData['currency'] ?? 'EUR',
          'default_language': hotelData['defaultLanguage'] ?? 'en',
          'check_in_hour': hotelData['checkInHour'] ?? '14:00',
          'check_out_hour': hotelData['checkOutHour'] ?? '11:00',
          'default_room_price': hotelData['defaultRoomPrice'] ?? 0.0,
          'logo_url': hotelData['logoUrl'],
          if (currentUserId != null) 'user_id': currentUserId,
          'updated_at': DateTime.now().toIso8601String(),
        });
        pushed++;
        debugPrint('Hotel pushed to Supabase: ${hotelData['name']}');
      }

      // 1. Push local room_types to Supabase
      final localRoomTypes = await (_localDb.db.select(_localDb.db.roomTypes)..where((t) => t.hotelId.equals(hotelId))).get();
      for (final type in localRoomTypes) {
        await _client.from('room_types').upsert({
          'id': type.id,
          'hotel_id': hotelId,
          'name': type.name,
          'price': type.price,
          'description': type.description,
          'updated_at': DateTime.now().toIso8601String(),
        });
        pushed++;
      }

      // 2. Push local rooms to Supabase
      final localRooms = await _localDb.fetchRooms(hotelId);
      for (final room in localRooms) {
        await _client.from('rooms').upsert({
          'id': room.id,
          'hotel_id': hotelId,
          'room_type_id': room.type?.id,
          'name': room.name,
          'capacity': room.capacity,
          'status': room.status.name,
          'sort_order': room.sortOrder,
          'is_caravan': room.isCaravan,
          'license_plate': room.licensePlate,
          'updated_at': DateTime.now().toIso8601String(),
        });
        pushed++;
      }

      // 3. Push local guests to Supabase
      final localGuests = await _localDb.fetchGuests(hotelId);
      for (final guest in localGuests) {
        await _client.from('guests').upsert({
          'id': guest.id,
          'hotel_id': hotelId,
          'name': guest.name,
          'email': guest.email,
          'phone': guest.phone,
          'language': guest.languageCode,
          'visit_count': guest.visitCount,
          'total_spent': guest.totalSpent,
          'is_banned': guest.isBanned,
          'notes': guest.notes,
          'birth_date': cloudWallClockToString(guest.birthDate),
          'gender': guest.gender,
          'identity_no': guest.identityNo,
          'updated_at': DateTime.now().toIso8601String(),
        });
        pushed++;
      }

      // 4. Push local bookings to Supabase
      final localBookings = await _localDb.fetchBookings(hotelId);
      final deletedBeforePush = await deletionStore.deletedIds(hotelId: hotelId);
      var hasDeadlineColumns = true;
      for (final booking in localBookings) {
        if (deletedBeforePush.contains(booking.id)) continue;
        final payload = <String, dynamic>{
          'id': booking.id,
          'hotel_id': hotelId,
          'room_id': booking.room.id,
          'guest_id': booking.guest.id,
          'check_in': cloudWallClockToString(booking.checkIn),
          'check_out': cloudWallClockToString(booking.checkOut),
          'price_total': booking.priceTotal,
          'status': booking.status.name,
          'payment_status': booking.paymentStatus.name,
          'source': booking.source,
          'is_hourly': booking.isHourly,
          'notes': booking.notes,
          'odometer_start': booking.odometerStart,
          'odometer_end': booking.odometerEnd,
          'fuel_level': booking.fuelLevel,
          'fuel_level_return': booking.fuelLevelReturn,
          'deposit_amount': booking.depositAmount,
          'delivery_location': booking.deliveryLocation,
          'return_location': booking.returnLocation,
          'updated_at': DateTime.now().toIso8601String(),
        };
        if (hasDeadlineColumns) {
          try {
            await _client.from('bookings').upsert({
              ...payload,
              'hold_until': booking.holdUntil?.toUtc().toIso8601String(),
              'payment_due_at': booking.paymentDueAt?.toUtc().toIso8601String(),
            });
            pushed++;
            continue;
          } on PostgrestException catch (error) {
            if (error.code != 'PGRST204' ||
                !(error.message.contains('hold_until') ||
                    error.message.contains('payment_due_at'))) {
              rethrow;
            }
            hasDeadlineColumns = false;
          }
        }
        await _client.from('bookings').upsert(payload);
        pushed++;
      }

      // 5. Push local payments to Supabase
      final localPaymentsQuery = _localDb.db.select(_localDb.db.payments).join([
        innerJoin(_localDb.db.bookings, _localDb.db.bookings.id.equalsExp(_localDb.db.payments.bookingId))
      ])..where(_localDb.db.bookings.hotelId.equals(hotelId));
      final localPaymentsRows = await localPaymentsQuery.get();
      for (final row in localPaymentsRows) {
        final payment = row.readTable(_localDb.db.payments);
        await _client.from('payments').upsert({
          'id': payment.id,
          'booking_id': payment.bookingId,
          'amount': payment.amount,
          'date': cloudWallClockToString(payment.date),
          'method': payment.method,
          'type': payment.type,
          'notes': payment.notes,
          'updated_at': DateTime.now().toIso8601String(),
        });
        pushed++;
      }

      // 6. Push local expenses to Supabase
      final localExpenses = await (_localDb.db.select(_localDb.db.expenses)..where((t) => t.hotelId.equals(hotelId))).get();
      for (final expense in localExpenses) {
        await _client.from('expenses').upsert({
          'id': expense.id,
          'hotel_id': hotelId,
          'description': expense.description,
          'amount': expense.amount,
          'date': cloudWallClockToString(expense.date),
          'category': expense.category,
          'updated_at': DateTime.now().toIso8601String(),
        });
        pushed++;
      }

      // 7. Push local message_templates to Supabase
      final localTemplates = await (_localDb.db.select(_localDb.db.messageTemplates)..where((t) => t.hotelId.equals(hotelId))).get();
      for (final t in localTemplates) {
        await _client.from('message_templates').upsert({
          'id': t.id,
          'hotel_id': hotelId,
          'code': t.code,
          'language': t.language,
          'title': t.title,
          'body': t.body,
          'is_custom': t.isCustom,
          'updated_at': DateTime.now().toIso8601String(),
        });
        pushed++;
      }

      // 8. Push local messages_log to Supabase
      final localMessagesLog = await (_localDb.db.select(_localDb.db.messagesLog)..where((t) => t.hotelId.equals(hotelId))).get();
      for (final log in localMessagesLog) {
        await _client.from('messages_log').upsert({
          'id': log.id,
          'hotel_id': hotelId,
          'guest_id': log.guestId,
          'template_code': log.templateCode,
          'language': log.language,
          'rendered_body': log.renderedBody,
          'channel': log.channel,
          'created_at': cloudWallClockToString(log.createdAt),
          'updated_at': DateTime.now().toIso8601String(),
        });
        pushed++;
      }

      // 9. Push local guest_documents to Supabase
      final localDocsQuery = _localDb.db.select(_localDb.db.guestDocuments).join([
        innerJoin(_localDb.db.guests, _localDb.db.guests.id.equalsExp(_localDb.db.guestDocuments.guestId))
      ])..where(_localDb.db.guests.hotelId.equals(hotelId));
      final localDocsRows = await localDocsQuery.get();
      for (final row in localDocsRows) {
        final doc = row.readTable(_localDb.db.guestDocuments);
        await _client.from('guest_documents').upsert({
          'id': doc.id,
          'guest_id': doc.guestId,
          'file_path': doc.filePath,
          'description': doc.description,
          'created_at': cloudWallClockToString(doc.createdAt),
          'updated_at': DateTime.now().toIso8601String(),
        });
        pushed++;
      }

      // ==========================================
      // PULL FLOW (Cloud -> Local)
      // ==========================================

      // 1. Pull remote room_types
      final remoteRoomTypes = await _client.from('room_types').select().eq('hotel_id', hotelId);
      for (final row in remoteRoomTypes) {
        await _localDb.db.into(_localDb.db.roomTypes).insert(
          RoomTypesCompanion.insert(
            id: row['id'],
            hotelId: hotelId,
            name: row['name'],
            price: Value((row['price'] as num?)?.toDouble() ?? 0.0),
            description: Value(row['description']),
          ),
          mode: InsertMode.insertOrReplace,
        );
        pulled++;
      }

      // 2. Pull remote rooms
      final remoteRooms = await _client.from('rooms').select().eq('hotel_id', hotelId);
      for (final row in remoteRooms) {
        await _localDb.db.into(_localDb.db.rooms).insert(
          RoomsCompanion.insert(
            id: row['id'],
            hotelId: hotelId,
            name: row['name'],
            capacity: Value(row['capacity'] ?? 2),
            status: Value(row['status'] ?? 'clean'),
            sortOrder: Value(row['sort_order'] ?? 0),
            roomTypeId: Value(row['room_type_id']),
            isCaravan: Value(row['is_caravan'] ?? false),
            licensePlate: Value(row['license_plate']),
          ),
          mode: InsertMode.insertOrReplace,
        );
        pulled++;
      }

      // 3. Pull remote guests
      final remoteGuests = await _client.from('guests').select().eq('hotel_id', hotelId);
      for (final row in remoteGuests) {
        await _localDb.db.into(_localDb.db.guests).insert(
          GuestsCompanion.insert(
            id: row['id'],
            hotelId: hotelId,
            name: row['name'] ?? row['full_name'] ?? '',
            phone: Value(row['phone']),
            email: Value(row['email']),
            language: Value(row['language'] ?? row['language_code'] ?? 'en'),
            visitCount: Value(row['visit_count'] ?? 0),
            totalSpent: Value((row['total_spent'] as num?)?.toDouble() ?? 0.0),
            isBanned: Value(row['is_banned'] ?? false),
            notes: Value(row['notes']),
            identityNo: Value(row['identity_no'] ?? row['national_id']),
            birthDate: Value(tryParseCloudWallClock(row['birth_date'])),
            gender: Value(row['gender']),
          ),
          mode: InsertMode.insertOrReplace,
        );
        pulled++;
      }

      // 4. Pull remote bookings
      final remoteBookings = await _client.from('bookings').select().eq('hotel_id', hotelId);
      await _localDb.db.transaction(() async {
        final deleted = await deletionStore.deletedIds(hotelId: hotelId);
        for (final row in remoteBookings) {
          if (deleted.contains(row['id'])) continue;
          final deadlines = await _readBookingDeadlines(row);
          await _localDb.db.into(_localDb.db.bookings).insert(
            BookingsCompanion.insert(
              id: row['id'],
              hotelId: hotelId,
              roomId: row['room_id'],
              guestId: row['guest_id'],
              checkIn: parseCloudWallClock(row['check_in']),
              checkOut: parseCloudWallClock(row['check_out']),
              status: Value(row['status'] ?? 'reserved'),
              source: Value(row['source'] ?? 'direct'),
              priceTotal: Value((row['price_total'] ?? row['total_price'] as num?)?.toDouble()),
              paymentStatus: Value(row['payment_status'] ?? 'unpaid'),
              notes: Value(row['notes']),
              isHourly: Value(row['is_hourly'] ?? false),
              odometerStart: Value((row['odometer_start'] as num?)?.toDouble()),
              odometerEnd: Value((row['odometer_end'] as num?)?.toDouble()),
              fuelLevel: Value(row['fuel_level']),
              fuelLevelReturn: Value(row['fuel_level_return']),
              depositAmount: Value((row['deposit_amount'] as num?)?.toDouble()),
              deliveryLocation: Value(row['delivery_location']),
              returnLocation: Value(row['return_location']),
              holdUntil: Value(deadlines.hold),
              paymentDueAt: Value(deadlines.payment),
            ),
            mode: InsertMode.insertOrReplace,
          );
          pulled++;
        }
      });

      // 5. Pull remote payments
      final remotePaymentsRaw = await _client.from('payments').select();
      final remoteBookingsIds = remoteBookings.map((b) => b['id'] as String).toSet();
      final remotePayments = remotePaymentsRaw.where((p) => remoteBookingsIds.contains(p['booking_id'])).toList();
      final deletedForPayments = await deletionStore.deletedIds(hotelId: hotelId);
      for (final row in remotePayments) {
        if (deletedForPayments.contains(row['booking_id'])) continue;
        await _localDb.db.into(_localDb.db.payments).insert(
          PaymentsCompanion.insert(
            id: row['id'],
            bookingId: row['booking_id'],
            amount: (row['amount'] as num).toDouble(),
            date: parseCloudWallClock(row['date']),
            method: Value(row['method'] ?? 'cash'),
            type: Value(row['type'] ?? 'payment'),
            notes: Value(row['notes']),
          ),
          mode: InsertMode.insertOrReplace,
        );
        pulled++;
      }

      // 6. Pull remote expenses
      final remoteExpenses = await _client.from('expenses').select().eq('hotel_id', hotelId);
      for (final row in remoteExpenses) {
        await _localDb.db.into(_localDb.db.expenses).insert(
          ExpensesCompanion.insert(
            id: row['id'],
            hotelId: hotelId,
            description: row['description'],
            amount: (row['amount'] as num).toDouble(),
            date: parseCloudWallClock(row['date']),
            category: Value(row['category'] ?? 'Other'),
          ),
          mode: InsertMode.insertOrReplace,
        );
        pulled++;
      }

      // 7. Pull remote message_templates
      final remoteTemplates = await _client.from('message_templates').select().eq('hotel_id', hotelId);
      for (final row in remoteTemplates) {
        await _localDb.db.into(_localDb.db.messageTemplates).insert(
          MessageTemplatesCompanion.insert(
            id: row['id'],
            hotelId: Value(hotelId),
            code: row['code'],
            language: row['language'],
            title: row['title'],
            body: row['body'],
            isCustom: Value(row['is_custom'] ?? false),
          ),
          mode: InsertMode.insertOrReplace,
        );
        pulled++;
      }

      // 8. Pull remote messages_log
      final remoteMessagesLog = await _client.from('messages_log').select().eq('hotel_id', hotelId);
      for (final row in remoteMessagesLog) {
        await _localDb.db.into(_localDb.db.messagesLog).insert(
          MessagesLogCompanion.insert(
            id: row['id'],
            hotelId: hotelId,
            guestId: Value(row['guest_id']),
            templateCode: row['template_code'],
            language: row['language'],
            renderedBody: row['rendered_body'],
            channel: row['channel'],
            createdAt: Value(parseCloudWallClock(row['created_at'])),
          ),
          mode: InsertMode.insertOrReplace,
        );
        pulled++;
      }

      // 9. Pull remote guest_documents
      final remoteDocsRaw = await _client.from('guest_documents').select();
      final remoteGuestsIds = remoteGuests.map((g) => g['id'] as String).toSet();
      final remoteDocs = remoteDocsRaw.where((d) => remoteGuestsIds.contains(d['guest_id'])).toList();
      for (final row in remoteDocs) {
        await _localDb.db.into(_localDb.db.guestDocuments).insert(
          GuestDocumentsCompanion.insert(
            id: row['id'],
            guestId: row['guest_id'],
            filePath: row['file_path'],
            description: Value(row['description']),
            createdAt: Value(parseCloudWallClock(row['created_at'])),
          ),
          mode: InsertMode.insertOrReplace,
        );
        pulled++;
      }

      // Update last sync time
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_lastSyncKey, DateTime.now().millisecondsSinceEpoch);

      debugPrint('Sync completed: pushed=$pushed, pulled=$pulled');
      return SyncResult(
        success: true,
        pushedCount: pushed,
        pulledCount: pulled,
      );
    } catch (e) {
      debugPrint('Sync error: $e');
      return SyncResult(success: false, error: e.toString());
    }
  }

  /// Push hotel data to cloud
  Future<void> pushHotel(String hotelId, String name, String currency) async {
    if (!_isReady) return;

    try {
      final user = await _localDb.getLoggedInUser();
      if (user == null || !PlanLimits.isPremium(user.plan)) return;
      final hotelData = await _localDb.getHotel();
      final logoUrl = hotelData?['logoUrl'];
      final currentUserId = _client.auth.currentUser?.id;
      await _client.from('hotels').upsert({
        'id': hotelId,
        'name': name,
        'currency': currency,
        'logo_url': logoUrl,
        if (currentUserId != null) 'user_id': currentUserId,
        'updated_at': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      debugPrint('Push hotel error: $e');
    }
  }

  /// Upload hotel logo to Supabase Storage
  Future<String?> uploadHotelLogo(String hotelId, Uint8List fileBytes, String fileName) async {
    if (!_isReady) return null;
    try {
      final user = await _localDb.getLoggedInUser();
      if (user == null || !PlanLimits.isPremium(user.plan)) return null;
      final path = 'logos/$hotelId/$fileName';
      try {
        await _client.storage.from('hotel-logos').uploadBinary(
          path,
          fileBytes,
          fileOptions: const FileOptions(upsert: true),
        );
      } catch (e) {
        // Create bucket if it doesn't exist
        debugPrint('Hotel logos bucket not found or error, creating: $e');
        try {
          await _client.storage.createBucket('hotel-logos', const BucketOptions(public: true));
          await _client.storage.from('hotel-logos').uploadBinary(
            path,
            fileBytes,
            fileOptions: const FileOptions(upsert: true),
          );
        } catch (err) {
          debugPrint('Failed to create bucket and upload: $err');
          rethrow;
        }
      }
      return _client.storage.from('hotel-logos').getPublicUrl(path);
    } catch (e) {
      debugPrint('Supabase upload logo error: $e');
      return null;
    }
  }

  Future<void> linkCurrentUserToHotel(String hotelId) async {
    if (!_isReady) return;

    final user = _client.auth.currentUser;
    if (user == null) return;

    try {
      // 1. Update user metadata in auth.users
      await _client.auth.updateUser(
        UserAttributes(data: {
          ...(user.userMetadata ?? const <String, dynamic>{}),
          'boutiflow_hotel_id': hotelId,
        }),
      );

      // 2. Fetch local hotel details and push basic details to Supabase
      final hotelData = await _localDb.getHotel();
      if (hotelData != null) {
        await _client.from('hotels').upsert({
          'id': hotelId,
          'name': hotelData['name'] ?? 'Boutique Hotel',
          'currency': hotelData['currency'] ?? 'EUR',
          'default_language': hotelData['defaultLanguage'] ?? 'en',
          'check_in_hour': hotelData['checkInHour'] ?? '14:00',
          'check_out_hour': hotelData['checkOutHour'] ?? '11:00',
          'default_room_price': hotelData['defaultRoomPrice'] ?? 0.0,
          'user_id': user.id,
          'updated_at': DateTime.now().toIso8601String(),
        });
      }

      // 3. Get local user plan status. NOTE: users.plan is written by the
      // client itself and is informational only; it must never be used to
      // grant premium access (RevenueCat is the source of truth).
      final localUser = await _localDb.getLoggedInUser();
      final planStr = localUser?.plan.name ?? 'free';

      // 4. Upsert user info into public.users table
      await _client.from('users').upsert({
        'id': user.id,
        'email': user.email ?? '',
        'password_hash': 'social_login',
        'hotel_id': hotelId,
        'role': 'owner',
        'plan': planStr,
        'created_at': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      debugPrint('Link current user to hotel error: $e');
    }
  }

  Future<RestoreResult> restoreBusinessProfileFromCloud(
    String targetHotelId,
  ) async {
    if (!_isReady) {
      return RestoreResult(success: false, error: 'Supabase not initialized');
    }

    try {
      final rows = await _client
          .from('hotels')
          .select()
          .eq('id', targetHotelId)
          .limit(1);
      if (rows.isEmpty) {
        return RestoreResult(success: false, error: 'Hotel not found');
      }

      final row = rows.first;
      await _localDb.upsertHotelProfile(
        id: targetHotelId,
        name: row['name']?.toString() ?? 'BoutiFlow',
        languageCode: row['default_language']?.toString() ?? 'en',
        currency: row['currency']?.toString(),
        checkInHour: row['check_in_hour']?.toString(),
        checkOutHour: row['check_out_hour']?.toString(),
        defaultRoomPrice: (row['default_room_price'] as num?)?.toDouble(),
        logoUrl: row['logo_url']?.toString(),
      );

      return RestoreResult(success: true, restoredCount: 1);
    } catch (e) {
      debugPrint('Restore business profile error: $e');
      return RestoreResult(success: false, error: e.toString());
    }
  }

  /// Restore data from cloud by finding hotelId through any existing data
  Future<RestoreResult> restoreFromCloud(String targetHotelId) async {
    if (!_isReady) {
      return RestoreResult(success: false, error: 'Supabase not initialized');
    }

    try {
      int restored = 0;

      // 1. Restore room_types
      final roomTypesData = await _client.from('room_types').select().eq('hotel_id', targetHotelId);
      for (final row in roomTypesData) {
        await _localDb.db.into(_localDb.db.roomTypes).insert(
          RoomTypesCompanion.insert(
            id: row['id'],
            hotelId: targetHotelId,
            name: row['name'],
            price: Value((row['price'] as num?)?.toDouble() ?? 0.0),
            description: Value(row['description']),
          ),
          mode: InsertMode.insertOrReplace,
        );
        restored++;
      }

      // 2. Restore rooms
      final roomsData = await _client.from('rooms').select().eq('hotel_id', targetHotelId);
      for (final row in roomsData) {
        await _localDb.db.into(_localDb.db.rooms).insert(
          RoomsCompanion.insert(
            id: row['id'],
            hotelId: targetHotelId,
            name: row['name'],
            capacity: Value(row['capacity'] ?? 2),
            status: Value(row['status'] ?? 'clean'),
            sortOrder: Value(row['sort_order'] ?? 0),
            roomTypeId: Value(row['room_type_id']),
            isCaravan: Value(row['is_caravan'] ?? false),
            licensePlate: Value(row['license_plate']),
          ),
          mode: InsertMode.insertOrReplace,
        );
        restored++;
      }

      // 3. Restore guests
      final guestsData = await _client.from('guests').select().eq('hotel_id', targetHotelId);
      for (final row in guestsData) {
        await _localDb.db.into(_localDb.db.guests).insert(
          GuestsCompanion.insert(
            id: row['id'],
            hotelId: targetHotelId,
            name: row['name'] ?? row['full_name'] ?? '',
            phone: Value(row['phone']),
            email: Value(row['email']),
            language: Value(row['language'] ?? row['language_code'] ?? 'en'),
            visitCount: Value(row['visit_count'] ?? 0),
            totalSpent: Value((row['total_spent'] as num?)?.toDouble() ?? 0.0),
            isBanned: Value(row['is_banned'] ?? false),
            notes: Value(row['notes']),
            identityNo: Value(row['identity_no'] ?? row['national_id']),
            birthDate: Value(tryParseCloudWallClock(row['birth_date'])),
            gender: Value(row['gender']),
          ),
          mode: InsertMode.insertOrReplace,
        );
        restored++;
      }

      // 4. Restore bookings
      final remoteBookingsData = await _client.from('bookings').select()
          .eq('hotel_id', targetHotelId);
      final bookingsData = <Map<String, dynamic>>[];
      await _localDb.db.transaction(() async {
        final deleted = await BookingDeletionStore(_localDb.db)
            .deletedIds(hotelId: targetHotelId);
        bookingsData.addAll(remoteBookingsData
            .where((row) => !deleted.contains(row['id'])));
        for (final row in bookingsData) {
          final deadlines = await _readBookingDeadlines(row);
          await _localDb.db.into(_localDb.db.bookings).insert(
            BookingsCompanion.insert(
              id: row['id'],
              hotelId: targetHotelId,
              roomId: row['room_id'],
              guestId: row['guest_id'],
              checkIn: parseCloudWallClock(row['check_in']),
              checkOut: parseCloudWallClock(row['check_out']),
              status: Value(row['status'] ?? 'reserved'),
              source: Value(row['source'] ?? 'direct'),
              priceTotal: Value((row['price_total'] ?? row['total_price'] as num?)?.toDouble()),
              paymentStatus: Value(row['payment_status'] ?? 'unpaid'),
              notes: Value(row['notes']),
              isHourly: Value(row['is_hourly'] ?? false),
              odometerStart: Value((row['odometer_start'] as num?)?.toDouble()),
              odometerEnd: Value((row['odometer_end'] as num?)?.toDouble()),
              fuelLevel: Value(row['fuel_level']),
              fuelLevelReturn: Value(row['fuel_level_return']),
              depositAmount: Value((row['deposit_amount'] as num?)?.toDouble()),
              deliveryLocation: Value(row['delivery_location']),
              returnLocation: Value(row['return_location']),
              holdUntil: Value(deadlines.hold),
              paymentDueAt: Value(deadlines.payment),
            ),
            mode: InsertMode.insertOrReplace,
          );
          restored++;
        }

      });

      // 5. Restore payments
      final paymentsDataRaw = await _client.from('payments').select();
      final targetBookingsIds = bookingsData.map((b) => b['id'] as String).toSet();
      final paymentsData = paymentsDataRaw.where((p) => targetBookingsIds.contains(p['booking_id'])).toList();
      for (final row in paymentsData) {
        await _localDb.db.into(_localDb.db.payments).insert(
          PaymentsCompanion.insert(
            id: row['id'],
            bookingId: row['booking_id'],
            amount: (row['amount'] as num).toDouble(),
            date: parseCloudWallClock(row['date']),
            method: Value(row['method'] ?? 'cash'),
            type: Value(row['type'] ?? 'payment'),
            notes: Value(row['notes']),
          ),
          mode: InsertMode.insertOrReplace,
        );
        restored++;
      }

      // 6. Restore expenses
      final expensesData = await _client.from('expenses').select().eq('hotel_id', targetHotelId);
      for (final row in expensesData) {
        await _localDb.db.into(_localDb.db.expenses).insert(
          ExpensesCompanion.insert(
            id: row['id'],
            hotelId: targetHotelId,
            description: row['description'],
            amount: (row['amount'] as num).toDouble(),
            date: parseCloudWallClock(row['date']),
            category: Value(row['category'] ?? 'Other'),
          ),
          mode: InsertMode.insertOrReplace,
        );
        restored++;
      }

      // 7. Restore message_templates
      final templatesData = await _client.from('message_templates').select().eq('hotel_id', targetHotelId);
      for (final row in templatesData) {
        await _localDb.db.into(_localDb.db.messageTemplates).insert(
          MessageTemplatesCompanion.insert(
            id: row['id'],
            hotelId: Value(targetHotelId),
            code: row['code'],
            language: row['language'],
            title: row['title'],
            body: row['body'],
            isCustom: Value(row['is_custom'] ?? false),
          ),
          mode: InsertMode.insertOrReplace,
        );
        restored++;
      }

      // 8. Restore messages_log
      final messagesLogData = await _client.from('messages_log').select().eq('hotel_id', targetHotelId);
      for (final row in messagesLogData) {
        await _localDb.db.into(_localDb.db.messagesLog).insert(
          MessagesLogCompanion.insert(
            id: row['id'],
            hotelId: targetHotelId,
            guestId: Value(row['guest_id']),
            templateCode: row['template_code'],
            language: row['language'],
            renderedBody: row['rendered_body'],
            channel: row['channel'],
            createdAt: Value(parseCloudWallClock(row['created_at'])),
          ),
          mode: InsertMode.insertOrReplace,
        );
        restored++;
      }

      // 9. Restore guest_documents
      final docsDataRaw = await _client.from('guest_documents').select();
      final targetGuestsIds = guestsData.map((g) => g['id'] as String).toSet();
      final docsData = docsDataRaw.where((d) => targetGuestsIds.contains(d['guest_id'])).toList();
      for (final row in docsData) {
        await _localDb.db.into(_localDb.db.guestDocuments).insert(
          GuestDocumentsCompanion.insert(
            id: row['id'],
            guestId: row['guest_id'],
            filePath: row['file_path'],
            description: Value(row['description']),
            createdAt: Value(parseCloudWallClock(row['created_at'])),
          ),
          mode: InsertMode.insertOrReplace,
        );
        restored++;
      }

      return RestoreResult(success: true, restoredCount: restored);
    } catch (e) {
      debugPrint('Restore error: $e');
      return RestoreResult(success: false, error: e.toString());
    }
  }

  /// Find hotelId from cloud by checking existing data
  Future<String?> findHotelIdFromCloud() async {
    if (!_isReady) return null;

    try {
      // Check rooms table for any hotelId
      final roomsData = await _client.from('rooms').select('hotel_id').limit(1);
      if (roomsData.isNotEmpty) {
        return roomsData.first['hotel_id'] as String?;
      }

      // Check guests table
      final guestsData =
          await _client.from('guests').select('hotel_id').limit(1);
      if (guestsData.isNotEmpty) {
        return guestsData.first['hotel_id'] as String?;
      }

      return null;
    } catch (e) {
      debugPrint('Find hotelId error: $e');
      return null;
    }
  }

  static String? linkedHotelIdFromMetadata(Map<String, dynamic>? metadata) {
    if (metadata == null) return null;
    final val = metadata['boutiflow_hotel_id'];
    if (val == null) return null;
    final valStr = val.toString().trim();
    if (valStr.isEmpty) return null;
    return valStr;
  }

  static bool supportsCloudFinanceForHotelId(String hotelId) {
    final uuidRegex = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    );
    return uuidRegex.hasMatch(hotelId);
  }

  static CloudRestoreMode cloudRestoreModeForPremiumAccess(bool isPremium) {
    return isPremium ? CloudRestoreMode.fullData : CloudRestoreMode.profileOnly;
  }

  static String? cloudHotelIdFromAuthScope({
    Map<String, dynamic>? metadata,
    String? authUserId,
    List<Map<String, dynamic>>? hotelsByAuthUser,
    Map<String, List<Map<String, dynamic>>>? legacyRowsByTable,
  }) {
    if (authUserId == null) return null;
    final mHotelId = linkedHotelIdFromMetadata(metadata);
    if (mHotelId != null) return mHotelId;

    if (hotelsByAuthUser != null && hotelsByAuthUser.isNotEmpty) {
      final hId = hotelsByAuthUser.first['id']?.toString();
      if (hId != null && hId.isNotEmpty) return hId;
    }

    if (legacyRowsByTable != null && legacyRowsByTable.containsKey('rooms')) {
      final list = legacyRowsByTable['rooms'];
      if (list != null && list.isNotEmpty) {
        final hId = list.first['hotel_id']?.toString();
        if (hId != null && hId.isNotEmpty) return hId;
      }
    }

    return authUserId;
  }

  static Map<String, dynamic> cloudHotelPayload({
    required String hotelId,
    required String name,
    required String currency,
    required String languageCode,
    required String checkInHour,
    required String checkOutHour,
    required double defaultRoomPrice,
    String? authUserId,
    DateTime? updatedAt,
  }) {
    return {
      'id': hotelId,
      'name': name,
      'currency': currency,
      'default_language': languageCode,
      'check_in_hour': checkInHour,
      'check_out_hour': checkOutHour,
      'default_room_price': defaultRoomPrice,
      if (authUserId != null) 'user_id': authUserId,
      if (updatedAt != null) 'updated_at': updatedAt.toIso8601String(),
    };
  }

  static Map<String, dynamic> cloudGuestPayload({
    required String id,
    required String hotelId,
    required String name,
    required String languageCode,
    String? authUserId,
    DateTime? updatedAt,
  }) {
    return {
      'id': id,
      'hotel_id': hotelId,
      'full_name': name,
      'language_code': languageCode,
      if (authUserId != null) 'user_id': authUserId,
      if (updatedAt != null) 'updated_at': updatedAt.toIso8601String(),
    };
  }

  static Map<String, dynamic> cloudUserInsertPayload({
    required String authUserId,
    required String email,
    required String hotelId,
  }) {
    return {
      'id': authUserId,
      'email': email,
      'password_hash': '',
      'role': 'owner',
      'hotel_id': hotelId,
      'plan': 'free',
    };
  }

  static Map<String, dynamic> cloudUserUpdatePayload({
    required String email,
    required String hotelId,
  }) {
    return {
      'email': email,
      'hotel_id': hotelId,
    };
  }

  static String? cloudGuestNameFromRow(Map<String, dynamic> row) {
    return row['full_name']?.toString() ?? row['name']?.toString();
  }

  static String? cloudGuestLanguageFromRow(Map<String, dynamic> row) {
    return row['language_code']?.toString() ?? row['language']?.toString();
  }

  static String? cloudGuestIdentityFromRow(Map<String, dynamic> row) {
    return row['national_id']?.toString() ?? row['identity_no']?.toString();
  }

  static double? cloudBookingPriceFromRow(Map<String, dynamic> row) {
    final val = row['total_price'] ?? row['price_total'];
    if (val is num) return val.toDouble();
    if (val is String) return double.tryParse(val);
    return null;
  }

  /// Permanently deletes the business' cloud backup, the public.users row and
  /// the Supabase auth account. Used ONLY by the explicit
  /// "Delete account and cloud data" action.
  ///
  /// Table deletes are best-effort (older schemas may lack some tables), but
  /// every delete is scoped explicitly to [hotelId] (or its bookings/guests),
  /// never relying on RLS alone. Throws [CloudAccountDeletionException] when
  /// the account itself could not be deleted, so the UI can report it.
  Future<void> wipeRemoteData(String hotelId) async {
    if (!_isReady) {
      throw const CloudAccountDeletionException('Supabase not initialized');
    }
    final user = await _localDb.getLoggedInUser();
    if (user == null) return;

    Future<void> attempt(String label, Future<void> Function() action) async {
      try {
        await action();
      } catch (e) {
        debugPrint('Wipe $label error: $e');
      }
    }

    Future<List<String>> idsOf(String table) async {
      try {
        final rows =
            await _client.from(table).select('id').eq('hotel_id', hotelId);
        return rows
            .map((row) => row['id']?.toString())
            .whereType<String>()
            .toList();
      } catch (e) {
        debugPrint('Wipe: could not list $table ids: $e');
        return const [];
      }
    }

    final bookingIds = await idsOf('bookings');
    final guestIds = await idsOf('guests');

    if (guestIds.isNotEmpty) {
      await attempt('guest_documents', () async {
        await _client
            .from('guest_documents')
            .delete()
            .inFilter('guest_id', guestIds);
      });
    }
    await attempt('messages_log', () async {
      await _client.from('messages_log').delete().eq('hotel_id', hotelId);
    });
    if (bookingIds.isNotEmpty) {
      await attempt('payments', () async {
        await _client.from('payments').delete().inFilter('booking_id', bookingIds);
      });
    }
    for (final table in const [
      'bookings',
      'rooms',
      'room_types',
      'guests',
      'expenses',
      'message_templates',
    ]) {
      await attempt(table, () async {
        await _client.from(table).delete().eq('hotel_id', hotelId);
      });
    }
    await attempt('hotels', () async {
      await _client.from('hotels').delete().eq('id', hotelId);
    });

    final authUserId = _client.auth.currentUser?.id;
    if (authUserId != null) {
      await attempt('users', () async {
        await _client.from('users').delete().eq('id', authUserId);
      });
    }

    // Deleting the login account is the part the App Store requires; surface
    // its failure instead of reporting success.
    try {
      await _client.rpc('delete_user_account');
    } catch (e) {
      debugPrint('Wipe auth user error: $e');
      throw CloudAccountDeletionException(e.toString());
    }

    debugPrint('Supabase remote data and account deleted for hotel: $hotelId');
  }
}

class CloudAccountDeletionException implements Exception {
  const CloudAccountDeletionException(this.message);
  final String message;

  @override
  String toString() => 'CloudAccountDeletionException: $message';
}

/// Result of restore operation
class RestoreResult {
  final bool success;
  final String? error;
  final int restoredCount;

  RestoreResult({
    required this.success,
    this.error,
    this.restoredCount = 0,
  });
}

/// Result of sync operation
class SyncResult {
  final bool success;
  final String? error;
  final int pushedCount;
  final int pulledCount;

  SyncResult({
    required this.success,
    this.error,
    this.pushedCount = 0,
    this.pulledCount = 0,
  });
}
