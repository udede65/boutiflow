import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:roompilot_flutter/app.dart';
import 'package:roompilot_flutter/core/theme/app_system_ui.dart';
import 'package:roompilot_flutter/router/app_router.dart';
import 'package:roompilot_flutter/state/app_state.dart';

class _TestState extends AppStateNotifier {
  _TestState(this.mode);
  final ThemeMode mode;

  @override
  AppState build() => AppState(
        isAuthenticated: false,
        selectedLocale: 'en',
        themeMode: mode,
      );
}

void main() {
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('dark status icons with and without AppBar in $mode',
        (tester) async {
      final overlays = <Map<dynamic, dynamic>>[];
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemChrome.setSystemUIOverlayStyle') {
          overlays.add(call.arguments as Map<dynamic, dynamic>);
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      tester.view.padding = FakeViewPadding(top: 24);
      addTearDown(tester.view.resetPadding);

      // Reset the cached platform style so each case checks a real update.
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
      await tester.pump();
      overlays.clear();

      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const Scaffold()),
        GoRoute(
          path: '/detail',
          builder: (_, __) => Scaffold(
            backgroundColor: const Color(0xFFFFFBEB),
            appBar: AppBar(title: const Text('Detail')),
          ),
        ),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          routerProvider.overrideWithValue(router),
          appStateProvider.overrideWith(() => _TestState(mode)),
        ],
        child: const BoutiFlowApp(),
      ));
      await tester.pumpAndSettle();

      expect(overlays, isNotEmpty);
      expect(overlays.last['statusBarBrightness'], 'Brightness.light');
      expect(overlays.last['statusBarIconBrightness'], 'Brightness.dark');

      router.go('/detail');
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(AppBar));
      expect(
          Theme.of(context).appBarTheme.systemOverlayStyle, appStatusBarStyle);
      expect(tester.takeException(), isNull);
    });
  }
}
