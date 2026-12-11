import 'package:flutter/foundation.dart';
import 'package:posthog_flutter/posthog_flutter.dart';

class PosthogService {
  PosthogService._();
  static final instance = PosthogService._();

  static const String _defaultApiKey = 'phc_BEFXL9EBFSW8M8hp2SDRKVoC3SVWzjMRC865xG7VCLFD';
  static const String _defaultHost = 'https://eu.i.posthog.com';

  bool _isConfigured = false;
  bool get isConfigured => _isConfigured;

  /// Initialize PostHog service with project credentials
  Future<void> init({String? apiKey, String? host}) async {
    final key = apiKey ?? _defaultApiKey;
    final serverHost = host ?? _defaultHost;

    if (key == 'phc_PLACEHOLDER_KEY' || key.isEmpty) {
      debugPrint('[PostHog] API Key not configured yet. Running safely in standby mode.');
      return;
    }

    try {
      final config = createPosthogConfig(apiKey: key, host: serverHost);

      await Posthog().setup(config);
      _isConfigured = true;
      debugPrint('[PostHog] Initialized successfully with session replay enabled.');
    } catch (e) {
      debugPrint('[PostHog] Initialization error: $e');
    }
  }

  /// Track custom event
  Future<void> capture(String eventName, {Map<String, Object>? properties}) async {
    if (!_isConfigured) return;
    try {
      await Posthog().capture(
        eventName: eventName,
        properties: properties,
      );
      debugPrint('[PostHog] Captured event: $eventName');
    } catch (e) {
      debugPrint('[PostHog] Capture error: $e');
    }
  }

  /// Track screen navigation
  Future<void> screen(String screenName, {Map<String, Object>? properties}) async {
    if (!_isConfigured) return;
    try {
      await Posthog().screen(
        screenName: screenName,
        properties: properties,
      );
      debugPrint('[PostHog] Screen viewed: $screenName');
    } catch (e) {
      debugPrint('[PostHog] Screen error: $e');
    }
  }

  /// Identify user
  Future<void> identify(String userId, {Map<String, Object>? userProperties}) async {
    if (!_isConfigured) return;
    try {
      await Posthog().identify(
        userId: userId,
        userProperties: userProperties,
      );
      debugPrint('[PostHog] User identified: $userId');
    } catch (e) {
      debugPrint('[PostHog] Identify error: $e');
    }
  }

  /// Reset on logout
  Future<void> reset() async {
    if (!_isConfigured) return;
    try {
      await Posthog().reset();
      debugPrint('[PostHog] User session reset.');
    } catch (e) {
      debugPrint('[PostHog] Reset error: $e');
    }
  }
}

/// Keep behavior recordings while masking text, inputs and images on-device.
PostHogConfig createPosthogConfig({required String apiKey, required String host}) {
  return PostHogConfig(apiKey)
    ..host = host
    ..captureApplicationLifecycleEvents = true
    ..debug = kDebugMode
    ..sessionReplay = true
    ..sessionReplayConfig.sampleRate = 1.0
    ..sessionReplayConfig.maskAllTexts = true
    ..sessionReplayConfig.maskAllImages = true
    ..sessionReplayConfig.captureNativeScreens = false;
}
