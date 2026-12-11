import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/core/theme/neo_brutalist_theme.dart';
import 'package:roompilot_flutter/core/theme/picker_theme.dart';

void main() {
  testWidgets('the time picker uses BoutiFlow colors under a dark app theme',
      (tester) async {
    TimeOfDay? selected;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              selected = await showTimePicker(
                context: context,
                initialTime: const TimeOfDay(hour: 10, minute: 15),
                builder: buildBoutiFlowPicker,
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final ok = find.widgetWithText(TextButton, 'OK');
    final theme = TimePickerTheme.of(tester.element(ok));
    expect(theme.backgroundColor, NeoBrutalistTheme.cream);
    expect(theme.dialHandColor, NeoBrutalistTheme.yellow);
    expect(theme.entryModeIconColor, NeoBrutalistTheme.black);
    await tester.tap(ok);
    await tester.pumpAndSettle();

    expect(selected, const TimeOfDay(hour: 10, minute: 15));
    expect(tester.takeException(), isNull);
  });
}
