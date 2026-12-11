import 'dart:convert';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/core/models/entities.dart' show PlanType;
import 'package:roompilot_flutter/data/database.dart';
import 'package:roompilot_flutter/services/backup_service.dart';
import 'package:roompilot_flutter/services/boutiflow_service.dart';

const _hotelId = 'hotel_1';

Map<String, dynamic> _backup({int rooms = 0, int bookings = 0, int version = 1}) {
  return {
    'version': version,
    'timestamp': '2026-12-01T10:00:00.000',
    'rooms': [
      for (var i = 0; i < rooms; i++) {'id': 'room_$i', 'name': 'Room $i'},
    ],
    'bookings': [
      for (var i = 0; i < bookings; i++)
        {
          'id': 'booking_$i',
          'roomId': 'room_0',
          'guestId': 'guest_0',
          'checkIn': '2026-12-0${(i % 8) + 1}T14:00:00.000',
          'checkOut': '2026-12-0${(i % 8) + 2}T11:00:00.000',
        },
    ],
  };
}

void main() {
  late AppDatabase db;
  late BackupService backup;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    backup = BackupService(BoutiFlowService(db));
    await db.into(db.hotels).insert(
          HotelsCompanion.insert(id: _hotelId, name: 'Bouti'),
        );
  });

  tearDown(() => db.close());

  Future<int> roomCount() async => (await db.select(db.rooms).get()).length;

  test('cancelling the file picker reports cancelled and writes nothing',
      () async {
    final result = await backup.importData(
      _hotelId,
      plan: PlanType.premium,
      pickFileContent: () async => null,
    );
    expect(result.status, BackupImportStatus.cancelled);
    expect(await roomCount(), 0);
  });

  test('a file read error is reported as failed, not thrown', () async {
    final result = await backup.importData(
      _hotelId,
      plan: PlanType.premium,
      pickFileContent: () async => throw Exception('permission denied'),
    );
    expect(result.status, BackupImportStatus.failed);
  });

  test('non-JSON and non-backup files are reported as invalid', () async {
    for (final content in ['not json', '[1,2,3]', '{"foo": 1}',
      jsonEncode({'version': 1, 'rooms': 'oops'})]) {
      final result =
          await backup.importFromJson(_hotelId, content, plan: PlanType.premium);
      expect(result.status, BackupImportStatus.invalidFile, reason: content);
    }
    expect(await roomCount(), 0);
  });

  test('an unsupported backup version is reported, not thrown', () async {
    final result = await backup.importFromJson(
      _hotelId,
      jsonEncode(_backup(rooms: 1, version: 2)),
      plan: PlanType.premium,
    );
    expect(result.status, BackupImportStatus.unsupportedVersion);
    expect(await roomCount(), 0);
  });

  test('free users cannot import beyond the room limit', () async {
    final result = await backup.importFromJson(
      _hotelId,
      jsonEncode(_backup(rooms: 5)),
      plan: PlanType.free,
    );
    expect(result.status, BackupImportStatus.exceedsFreePlan);
    expect(result.roomCount, 5);
    expect(await roomCount(), 0);
  });

  test('free users cannot import beyond the booking limit', () async {
    final result = await backup.importFromJson(
      _hotelId,
      jsonEncode(_backup(rooms: 1, bookings: 8)),
      plan: PlanType.free,
    );
    expect(result.status, BackupImportStatus.exceedsFreePlan);
    expect(result.bookingCount, 8);
    expect(await roomCount(), 0);
  });

  test('existing rooms count towards the free limit (ids are merged)',
      () async {
    await db.into(db.rooms).insert(
          RoomsCompanion.insert(id: 'local_room', hotelId: _hotelId, name: 'L'),
        );
    final refused = await backup.importFromJson(
      _hotelId,
      jsonEncode(_backup(rooms: 2)),
      plan: PlanType.free,
    );
    expect(refused.status, BackupImportStatus.exceedsFreePlan);

    // Re-importing the same id does not count twice.
    final ok = await backup.importFromJson(
      _hotelId,
      jsonEncode({
        'version': 1,
        'rooms': [
          {'id': 'local_room', 'name': 'L'},
          {'id': 'room_x', 'name': 'X'},
        ],
      }),
      plan: PlanType.free,
    );
    expect(ok.status, BackupImportStatus.imported);
    expect(await roomCount(), 2);
  });

  test('premium users import everything', () async {
    final result = await backup.importFromJson(
      _hotelId,
      jsonEncode(_backup(rooms: 5)),
      plan: PlanType.premium,
    );
    expect(result.status, BackupImportStatus.imported);
    expect(await roomCount(), 5);
    final names = await (db.select(db.rooms)
          ..orderBy([(t) => OrderingTerm(expression: t.id)]))
        .map((r) => r.name)
        .get();
    expect(names.first, 'Room 0');
  });
}
