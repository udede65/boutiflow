import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/core/services/posthog_service.dart';

void main() {
  test('replay remains enabled with all text, inputs and images masked', () {
    final config = createPosthogConfig(
      apiKey: 'test-project-token',
      host: 'https://example.invalid',
    );
    expect(config.sessionReplay, isTrue);
    expect(config.sessionReplayConfig.sampleRate, 1.0);
    expect(config.sessionReplayConfig.maskAllTexts, isTrue);
    expect(config.sessionReplayConfig.maskAllImages, isTrue);
    expect(config.sessionReplayConfig.captureNativeScreens, isFalse);
    expect(config.captureApplicationLifecycleEvents, isTrue);
  });
}
