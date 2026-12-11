import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('release source does not include the temporary screenshot kit', () {
    expect(Directory('lib/features/screenshot').existsSync(), isFalse);
    expect(Directory('test/features/screenshot').existsSync(), isFalse);
    expect(
      File('test/features/settings/settings_screenshot_kit_test.dart')
          .existsSync(),
      isFalse,
    );

    for (final path in const [
      'lib/router/app_router.dart',
      'lib/features/settings/settings_page.dart',
      'lib/features/bookings/presentation/providers/booking_providers.dart',
      'lib/features/bookings/presentation/providers/room_providers.dart',
      'lib/state/app_state.dart',
    ]) {
      final source = File(path).readAsStringSync();
      expect(source, isNot(contains('screenshot')));
      expect(source, isNot(contains('Screenshot')));
      expect(source, isNot(contains('APPSTORE_SCREENSHOT_MODE')));
      expect(source, isNot(contains('/screenshot-kit')));
    }
  });
}
