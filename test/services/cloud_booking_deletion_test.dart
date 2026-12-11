import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:roompilot_flutter/data/database.dart';
import 'package:roompilot_flutter/services/booking_deletion_store.dart';
import 'package:roompilot_flutter/services/boutiflow_service.dart';
import 'package:roompilot_flutter/services/cloud_sync_service.dart';

import 'booking_deletion_store_test.dart' show seedBooking;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late SupabaseClient client;
  late CloudSyncService cloud;
  late List<http.Request> requests;
  var failDelete = false;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
    await seedBooking(db, 'deleted', 'hotel-a');
    await db.into(db.users).insert(UsersCompanion.insert(
          id: 'owner',
          email: 'test@example.com',
          passwordHash: 'test-only',
          hotelId: const Value('hotel-a'),
          plan: const Value('premium'),
        ));
    await BookingDeletionStore(db).deleteLocally('deleted');
    requests = [];
    failDelete = false;
    client = SupabaseClient('https://example.invalid', 'test-key',
        httpClient: MockClient((request) async {
      requests.add(request);
      final table = request.url.pathSegments.last;
      const headers = {'content-type': 'application/json'};
      if (request.method == 'DELETE') {
        if (failDelete) {
          return http.Response('{"message":"test offline failure"}', 503,
              request: request, headers: headers);
        }
        return http.Response('', 204, request: request);
      }
      if (request.method == 'GET' && table == 'bookings') {
        return http.Response(
            jsonEncode([
              for (final id in ['deleted', 'live'])
                {
                  'id': id,
                  'hotel_id': 'hotel-a',
                  'room_id': 'room-deleted',
                  'guest_id': 'guest-deleted',
                  'check_in': '2026-11-01T14:00:00',
                  'check_out': '2026-11-03T11:00:00',
                }
            ]),
            200,
            request: request,
            headers: headers);
      }
      if (request.method == 'GET' && table == 'payments') {
        return http.Response(
            jsonEncode([
              for (final id in ['deleted', 'live'])
                {
                  'id': 'payment-$id',
                  'booking_id': id,
                  'amount': 50,
                  'date': '2026-11-01T14:00:00',
                }
            ]),
            200,
            request: request,
            headers: headers);
      }
      return http.Response('[]', 200, request: request, headers: headers);
    }));
    cloud = CloudSyncService(BoutiFlowService(db), client: client);
  });

  tearDown(() async {
    await client.dispose();
    await db.close();
  });

  Future<void> expectOnlyLiveBooking() async {
    expect((await db.select(db.bookings).get()).map((b) => b.id), ['live']);
    expect(
        (await db.select(db.payments).get()).map((p) => p.bookingId), ['live']);
    expect(await BookingDeletionStore(db).deletedIds(hotelId: 'hotel-a'),
        {'deleted'});
  }

  test('cloud restore skips a deleted booking and its payments', () async {
    final result = await cloud.restoreFromCloud('hotel-a');
    expect(result.success, isTrue, reason: result.error);
    await expectOnlyLiveBooking();
  });

  test('sync deletes remotely first and ignores stale rows in the response',
      () async {
    final result = await cloud.syncNow('hotel-a');
    expect(result.success, isTrue, reason: result.error);
    await expectOnlyLiveBooking();
    final deletes = requests.where((r) => r.method == 'DELETE').toList();
    expect(
        deletes.map((r) => r.url.pathSegments.last), ['payments', 'bookings']);
    expect(deletes.last.url.queryParameters['hotel_id'], 'eq.hotel-a');
    expect(deletes.last.url.queryParameters['id'], 'in.("deleted")');
    expect(requests.first.method, 'DELETE');
  });

  test('failed remote deletion keeps the marker and retries on next sync',
      () async {
    failDelete = true;
    expect((await cloud.syncNow('hotel-a')).success, isFalse);
    expect(await db.select(db.bookings).get(), isEmpty);
    expect(await BookingDeletionStore(db).deletedIds(hotelId: 'hotel-a'),
        {'deleted'});
    failDelete = false;
    final result = await cloud.syncNow('hotel-a');
    expect(result.success, isTrue, reason: result.error);
    await expectOnlyLiveBooking();
  });
}
