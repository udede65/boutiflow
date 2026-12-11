import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:roompilot_flutter/core/services/review_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('ReviewService Tests', () {
    test('notifyBookingSaved increments booking counter and skips prompt on first booking', () async {
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('review_prompt_booking_count'), isNull);

      await ReviewService.instance.notifyBookingSaved();
      expect(prefs.getInt('review_prompt_booking_count'), equals(1));
      expect(prefs.getInt('review_prompt_last_time'), isNull);

      await ReviewService.instance.notifyBookingSaved();
      expect(prefs.getInt('review_prompt_booking_count'), equals(2));
    });

    test('notifyOcrScanCompleted increments OCR counter', () async {
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('review_prompt_ocr_count'), isNull);

      await ReviewService.instance.notifyOcrScanCompleted();
      expect(prefs.getInt('review_prompt_ocr_count'), equals(1));
    });

    test('notifyPdfExported increments PDF counter', () async {
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('review_prompt_pdf_count'), isNull);

      await ReviewService.instance.notifyPdfExported();
      expect(prefs.getInt('review_prompt_pdf_count'), equals(1));
    });

    test('notifyWhatsAppShared increments WhatsApp share counter', () async {
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('review_prompt_whatsapp_count'), isNull);

      await ReviewService.instance.notifyWhatsAppShared();
      expect(prefs.getInt('review_prompt_whatsapp_count'), equals(1));

      await ReviewService.instance.notifyWhatsAppShared();
      expect(prefs.getInt('review_prompt_whatsapp_count'), equals(2));
    });
  });
}
