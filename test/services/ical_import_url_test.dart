import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:roompilot_flutter/core/models/entities.dart';
import 'package:roompilot_flutter/services/ical_import_service.dart';

void main() {
  const room =
      Room(id: 'r', name: 'Cabin', capacity: 2, status: RoomStatus.clean);
  test('webcal normalizes to HTTPS and URL is stored per space', () async {
    SharedPreferences.setMockInitialValues({});
    final service = IcalImportService(client: MockClient((uri) async {
      expect(uri.url.toString(), 'https://example.com/calendar.ics');
      return http.Response(
          'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//BoutiFlow//Test//EN\r\nEND:VCALENDAR',
          200);
    }));
    await service.fetchAndParseIcal('webcal://example.com/calendar.ics', room);
    await service.saveIcalUrl('r', 'webcal://example.com/calendar.ics');
    expect(await service.getIcalUrl('r'), 'webcal://example.com/calendar.ics');
    expect(await service.getIcalUrl('other'), isNull);
  });
  for (final url in [
    'file:///tmp/calendar.ics',
    'javascript:alert(1)',
    'https://user:pass@example.com/test',
    'not a url'
  ]) {
    test('invalid URL rejected before network: $url', () async {
      var called = false;
      final service = IcalImportService(client: MockClient((uri) async {
        called = true;
        return http.Response('', 200);
      }));
      await expectLater(
          service.fetchAndParseIcal(url, room), throwsFormatException);
      expect(called, isFalse);
    });
  }
}
