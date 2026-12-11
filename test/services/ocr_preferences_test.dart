import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:roompilot_flutter/core/services/ocr_preferences.dart';

void main() {
  group('OCR Preferences & Provider Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('isConsentGranted returns false by default', () async {
      final consent = await OcrPreferences.isConsentGranted();
      expect(consent, isFalse);
    });

    test('setConsentGranted persists value correctly', () async {
      await OcrPreferences.setConsentGranted(true);
      final consent = await OcrPreferences.isConsentGranted();
      expect(consent, isTrue);
    });

    test('ocrConsentProvider loads default and handles toggles correctly', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Initially it builds synchronously as false
      expect(container.read(ocrConsentProvider), isFalse);

      // After toggle, it updates
      await container.read(ocrConsentProvider.notifier).toggle(true);
      expect(container.read(ocrConsentProvider), isTrue);

      // Verify persistence
      final consent = await OcrPreferences.isConsentGranted();
      expect(consent, isTrue);
    });
  });
}
