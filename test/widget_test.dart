// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:roompilot_flutter/app.dart';

void main() {
  testWidgets('renders login screen', (tester) async {
    SharedPreferences.setMockInitialValues({
      'selected_language_code': 'en',
      'has_seen_onboarding': true,
    });
    await tester.pumpWidget(const ProviderScope(child: BoutiFlowApp()));
    await tester.pumpAndSettle();
    expect(find.textContaining('BOUTIFLOW'), findsWidgets);
  });

  testWidgets('login back button exists and goes back to language selection', (tester) async {
    SharedPreferences.setMockInitialValues({
      'selected_language_code': 'en',
      'has_seen_onboarding': true,
    });
    await tester.pumpWidget(const ProviderScope(child: BoutiFlowApp()));
    await tester.pumpAndSettle();

    final backButton = find.byKey(const Key('login-back-button'));
    expect(backButton, findsOneWidget);

    await tester.tap(backButton);
    await tester.pumpAndSettle();

    expect(find.text('CHOOSE LANGUAGE'), findsOneWidget);
  });

  testWidgets('first launch follows a Ukrainian device language',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.platformDispatcher.localesTestValue = const [Locale('uk', 'UA')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await tester.pumpWidget(const ProviderScope(child: BoutiFlowApp()));
    await tester.pumpAndSettle();

    expect(find.text('ОБЕРІТЬ МОВУ'), findsOneWidget);
    expect(find.text('Українська'), findsOneWidget);
  });
}
