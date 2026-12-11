import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class OcrPreferences {
  static const _keyConsent = 'ocr_processing_consent_granted';

  static Future<bool> isConsentGranted() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyConsent) ?? false;
  }

  static Future<void> setConsentGranted(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyConsent, value);
  }
}

final ocrConsentProvider = NotifierProvider<OcrConsentNotifier, bool>(OcrConsentNotifier.new);

class OcrConsentNotifier extends Notifier<bool> {
  @override
  bool build() {
    _init();
    return false;
  }

  Future<void> _init() async {
    state = await OcrPreferences.isConsentGranted();
  }

  Future<void> toggle(bool value) async {
    await OcrPreferences.setConsentGranted(value);
    state = value;
  }
}
