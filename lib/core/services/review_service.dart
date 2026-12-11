import 'package:flutter/foundation.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ReviewService {
  ReviewService._();
  static final instance = ReviewService._();

  static const String _bookingCountKey = 'review_prompt_booking_count';
  static const String _ocrScanCountKey = 'review_prompt_ocr_count';
  static const String _pdfExportCountKey = 'review_prompt_pdf_count';
  static const String _whatsappShareCountKey = 'review_prompt_whatsapp_count';
  static const String _lastPromptedTimeKey = 'review_prompt_last_time';

  final InAppReview _inAppReview = InAppReview.instance;

  /// Call this when a booking is successfully saved
  Future<void> notifyBookingSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final currentCount = (prefs.getInt(_bookingCountKey) ?? 0) + 1;
      await prefs.setInt(_bookingCountKey, currentCount);
      debugPrint('[ReviewService] Booking saved. Count: $currentCount');

      // Trigger prompt after real usage milestones (never on the 1st test booking)
      if (currentCount == 3 || currentCount == 7 || currentCount == 15 || currentCount == 30) {
        await requestReviewIfNeeded(prefs);
      }
    } catch (e) {
      debugPrint('Error incrementing booking count for review: $e');
    }
  }

  /// Call this when guest ID/passport is successfully scanned via OCR
  Future<void> notifyOcrScanCompleted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final currentCount = (prefs.getInt(_ocrScanCountKey) ?? 0) + 1;
      await prefs.setInt(_ocrScanCountKey, currentCount);
      debugPrint('[ReviewService] OCR scan completed. Count: $currentCount');

      // Trigger prompt on 1st or 3rd successful scan
      if (currentCount == 1 || currentCount == 3) {
        await requestReviewIfNeeded(prefs);
      }
    } catch (e) {
      debugPrint('Error incrementing OCR count for review: $e');
    }
  }

  /// Call this when a PDF is successfully generated/exported
  Future<void> notifyPdfExported() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final currentCount = (prefs.getInt(_pdfExportCountKey) ?? 0) + 1;
      await prefs.setInt(_pdfExportCountKey, currentCount);
      debugPrint('[ReviewService] PDF exported. Count: $currentCount');

      // Trigger prompt if PDF export count is 1 or 3
      if (currentCount == 1 || currentCount == 3) {
        await requestReviewIfNeeded(prefs);
      }
    } catch (e) {
      debugPrint('Error incrementing PDF count for review: $e');
    }
  }

  /// Call this when a booking confirmation is shared via WhatsApp
  Future<void> notifyWhatsAppShared() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final currentCount = (prefs.getInt(_whatsappShareCountKey) ?? 0) + 1;
      await prefs.setInt(_whatsappShareCountKey, currentCount);
      debugPrint('[ReviewService] WhatsApp shared. Count: $currentCount');

      if (currentCount == 2 || currentCount == 5) {
        await requestReviewIfNeeded(prefs);
      }
    } catch (e) {
      debugPrint('Error incrementing WhatsApp share count for review: $e');
    }
  }

  /// Opens the App Store product page directly to prompt an explicit review
  Future<void> openAppStoreReview() async {
    try {
      await _inAppReview.openStoreListing(appStoreId: '6768113492');
    } catch (e) {
      debugPrint('[ReviewService] Error opening App Store page: $e');
    }
  }

  /// Check rules and trigger the native review dialog
  Future<void> requestReviewIfNeeded(SharedPreferences prefs) async {
    try {
      if (await _inAppReview.isAvailable()) {
        final lastPromptedMillis = prefs.getInt(_lastPromptedTimeKey) ?? 0;
        final now = DateTime.now();

        // Avoid prompting too frequently (at least 14 days gap)
        final fourteenDaysAgo = now.subtract(const Duration(days: 14));
        if (lastPromptedMillis == 0 ||
            DateTime.fromMillisecondsSinceEpoch(lastPromptedMillis).isBefore(fourteenDaysAgo)) {
          await _inAppReview.requestReview();
          await prefs.setInt(_lastPromptedTimeKey, now.millisecondsSinceEpoch);
          debugPrint('[ReviewService] Native review prompt requested.');
        } else {
          debugPrint('[ReviewService] Skipped: Prompted too recently.');
        }
      } else {
        debugPrint('[ReviewService] Native review API is not available on this device.');
      }
    } catch (e) {
      debugPrint('Error triggering review prompt: $e');
    }
  }
}
