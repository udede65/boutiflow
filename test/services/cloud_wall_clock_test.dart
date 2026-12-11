import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/services/cloud_sync_service.dart';

// These tests are timezone independent: they assert wall-clock components,
// which must hold for any device offset. To exercise a non-UTC zone explicitly
// run e.g. `TZ=America/New_York flutter test test/services/cloud_wall_clock_test.dart`.
void main() {
  test('reads a UTC timestamptz value back as the same local wall clock', () {
    // Local Dec 1 00:00 was historically stored as if it were UTC.
    final parsed = parseCloudWallClock('2026-12-01T00:00:00+00:00');

    expect(parsed.isUtc, isFalse);
    expect(
      [parsed.year, parsed.month, parsed.day, parsed.hour, parsed.minute],
      [2026, 12, 1, 0, 0],
    );
  });

  test('legacy naive strings and Z strings round-trip identically', () {
    for (final raw in [
      '2026-12-01T14:30:00',
      '2026-12-01T14:30:00Z',
      '2026-12-01T14:30:00.000Z',
      '2026-12-01 14:30:00+00',
    ]) {
      final parsed = parseCloudWallClock(raw);
      expect(parsed.isUtc, isFalse, reason: raw);
      expect(parsed, DateTime(2026, 12, 1, 14, 30), reason: raw);
    }
  });

  test('a non-UTC offset is normalized to its UTC wall clock', () {
    // Postgres may render timestamptz in a non-UTC session zone; the stored
    // value (14:30 "UTC") must still come back as 14:30 local.
    final parsed = parseCloudWallClock('2026-12-01T09:30:00-05:00');
    expect(parsed, DateTime(2026, 12, 1, 14, 30));
  });

  test('write then read preserves local wall clock in the current zone', () {
    final local = DateTime(2026, 12, 1, 0, 0);
    final written = cloudWallClockToString(local)!;

    expect(written, '2026-12-01T00:00:00.000Z');
    expect(parseCloudWallClock(written), local);
    // The device offset must not leak into the stored value.
    expect(written, isNot(contains(local.timeZoneOffset.toString())));
  });

  test('UTC instants are written using their local wall clock', () {
    final instant = DateTime.utc(2026, 6, 15, 12);
    final local = instant.toLocal();

    final roundTrip = parseCloudWallClock(cloudWallClockToString(instant));
    expect(roundTrip, DateTime(local.year, local.month, local.day, local.hour));
  });

  test('date-only values (e.g. birth dates) stay on the same day', () {
    expect(tryParseCloudWallClock('1990-05-01'), DateTime(1990, 5, 1));
    expect(tryParseCloudWallClock('1990-05-01T00:00:00+00:00'),
        DateTime(1990, 5, 1));
  });

  test('invalid and empty input', () {
    expect(tryParseCloudWallClock(null), isNull);
    expect(tryParseCloudWallClock(''), isNull);
    expect(tryParseCloudWallClock('not a date'), isNull);
    expect(cloudWallClockToString(null), isNull);
    expect(() => parseCloudWallClock('nope'), throwsFormatException);
  });
}
