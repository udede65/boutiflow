import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:roompilot_flutter/core/models/entities.dart' as entities;
import 'package:roompilot_flutter/data/database.dart';
import 'package:roompilot_flutter/services/boutiflow_service.dart';
import 'package:roompilot_flutter/services/ical_import_service.dart';
import 'package:roompilot_flutter/services/ical_room_import.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('auto-refresh is per link and a room cannot refresh twice at once',
      () async {
    SharedPreferences.setMockInitialValues({});
    final calendars = IcalImportService();
    const url = 'https://example.com/calendar.ics';
    await calendars.saveIcalUrl('r', url);
    expect(await calendars.isAutoRefreshEnabled('r'), isFalse);
    await calendars.setAutoRefreshEnabled('r', true);
    expect(await calendars.isAutoRefreshEnabled('r'), isTrue);
    expect(await calendars.isAutoRefreshEnabled('other'), isFalse);

    final pending = Completer<int>();
    final first = calendars.runRoomRefresh('r', () => pending.future);
    expect(await calendars.runRoomRefresh('r', () async => 2), isNull);
    pending.complete(1);
    expect(await first, 1);
    expect(await calendars.runRoomRefresh('r', () async => 3), 3);

    await calendars.removeIcalUrl('r');
    await calendars.saveRefresh('r', url, DateTime.now(), 0,
        saveLinkedUrl: false);
    expect(await calendars.getIcalUrl('r'), isNull);
    expect(await calendars.getLastRefresh('r', url), isNull);
    expect(await calendars.isAutoRefreshEnabled('r'), isFalse);
  });

  test(
      'refreshes once, identifies repeat and legacy entries, and reports conflicts',
      () async {
    SharedPreferences.setMockInitialValues({});
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final service = BoutiFlowService(db);
    const room = entities.Room(
        id: 'r', name: 'Cabin', capacity: 2, status: entities.RoomStatus.clean);
    const url = 'https://www.airbnb.com/calendar.ics';

    await db
        .into(db.hotels)
        .insert(HotelsCompanion.insert(id: 'h', name: 'Hotel'));
    await db
        .into(db.rooms)
        .insert(RoomsCompanion.insert(id: 'r', hotelId: 'h', name: 'Cabin'));
    await db.into(db.guests).insert(
        GuestsCompanion.insert(id: 'g', hotelId: 'h', name: 'Existing Guest'));
    await service.createBooking(
      id: 'legacy',
      hotelId: 'h',
      roomId: 'r',
      guestId: 'g',
      checkIn: DateTime(2027, 7, 11),
      checkOut: DateTime(2027, 7, 12),
      source: 'airbnb',
    );

    var moved = false;
    var valid = true;
    final calendars = IcalImportService(client: MockClient((_) async {
      final events = [
        _event('legacy', '20270711', '20270712'),
        _event('new', moved ? '20270720' : '20270712',
            moved ? '20270722' : '20270715'),
        if (!moved) _event('clash', '20270713', '20270716'),
      ];
      return http.Response(
        valid
            ? [
                'BEGIN:VCALENDAR',
                'VERSION:2.0',
                'PRODID:-//BoutiFlow//Test//EN',
                ...events,
                'END:VCALENDAR'
              ].join('\r\n')
            : '<html>error</html>',
        200,
      );
    }));

    Future<IcalRoomImportResult> refresh() => importRoomCalendar(
          calendars: calendars,
          service: service,
          hotelId: 'h',
          room: room,
          url: url,
          languageCode: 'en',
          fallbackGuest: 'External guest',
          guestNote: (source) => source,
        );

    final first = await refresh();
    expect((first.added, first.unchanged, first.conflicts), (1, 1, 1));
    expect(first.conflictDates, [
      (checkIn: DateTime(2027, 7, 13), checkOut: DateTime(2027, 7, 16)),
    ]);
    expect(await calendars.getIcalUrl(room.id), url);
    expect(
      await calendars.getLastRefresh(room.id, url),
      (at: first.refreshedAt, conflicts: 1),
    );
    expect(await calendars.getLastRefresh(room.id, '$url?new'), isNull);

    final second = await refresh();
    expect((second.added, second.unchanged, second.conflicts), (0, 2, 1));
    moved = true;
    final third = await refresh();
    expect((third.added, third.unchanged, third.conflicts), (0, 1, 1));
    expect(await service.fetchBookings('h'), hasLength(2));
    expect(await service.fetchGuests('h'), hasLength(2));

    valid = false;
    await expectLater(refresh(), throwsFormatException);
    expect(
      await calendars.getLastRefresh(room.id, url),
      (at: third.refreshedAt, conflicts: 1),
    );
  });
}

String _event(String uid, String start, String end) => [
      'BEGIN:VEVENT',
      'UID:$uid',
      'DTSTART;VALUE=DATE:$start',
      'DTEND;VALUE=DATE:$end',
      'SUMMARY:Guest $uid',
      'END:VEVENT',
    ].join('\r\n');
