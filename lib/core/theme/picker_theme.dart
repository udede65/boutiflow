import 'package:flutter/material.dart';

import 'app_system_ui.dart';
import 'neo_brutalist_theme.dart';

Widget buildBoutiFlowPicker(BuildContext context, Widget? child) {
  const cream = NeoBrutalistTheme.cream;
  const yellow = NeoBrutalistTheme.yellow;
  const black = NeoBrutalistTheme.black;
  const white = NeoBrutalistTheme.white;
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(16),
    side: const BorderSide(color: black, width: 3),
  );
  final fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: black, width: 2),
  );
  final actionStyle = TextButton.styleFrom(
    foregroundColor: black,
    textStyle: NeoBrutalistTheme.titleMedium,
  );
  final confirmStyle = actionStyle.copyWith(
    backgroundColor: const WidgetStatePropertyAll(yellow),
  );
  final selection = WidgetStateColor.resolveWith(
    (states) => states.contains(WidgetState.selected) ? yellow : white,
  );
  final dateSelection = WidgetStateProperty.resolveWith<Color?>(
    (states) => states.contains(WidgetState.selected) ? yellow : null,
  );

  return Theme(
    data: ThemeData(
      useMaterial3: true,
      colorScheme: const ColorScheme.light(
        primary: yellow,
        onPrimary: black,
        surface: cream,
        onSurface: black,
        onSurfaceVariant: black,
      ),
      scaffoldBackgroundColor: cream,
      appBarTheme: const AppBarTheme(
        iconTheme: IconThemeData(color: black),
        systemOverlayStyle: appStatusBarStyle,
      ),
      textButtonTheme: TextButtonThemeData(style: actionStyle),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: white,
        border: fieldBorder,
        focusedBorder: fieldBorder,
        labelStyle: NeoBrutalistTheme.bodyMedium,
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: cream,
        headerBackgroundColor: yellow,
        headerForegroundColor: black,
        headerHeadlineStyle: NeoBrutalistTheme.headlineMedium,
        headerHelpStyle: NeoBrutalistTheme.labelLarge,
        subHeaderForegroundColor: black,
        toggleButtonTextStyle: NeoBrutalistTheme.titleMedium,
        dayStyle: NeoBrutalistTheme.bodyMedium,
        weekdayStyle: NeoBrutalistTheme.bodySmall,
        yearStyle: NeoBrutalistTheme.bodyMedium,
        dayBackgroundColor: dateSelection,
        yearBackgroundColor: dateSelection,
        todayForegroundColor: const WidgetStatePropertyAll(black),
        todayBorder: const BorderSide(color: black, width: 2),
        rangePickerBackgroundColor: cream,
        rangePickerHeaderBackgroundColor: yellow,
        rangePickerHeaderForegroundColor: black,
        rangePickerHeaderHeadlineStyle: NeoBrutalistTheme.headlineMedium,
        rangePickerHeaderHelpStyle: NeoBrutalistTheme.labelLarge,
        rangeSelectionBackgroundColor: yellow.withValues(alpha: 0.35),
        dividerColor: black,
        cancelButtonStyle: actionStyle,
        confirmButtonStyle: confirmStyle,
        shape: shape,
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: cream,
        shape: shape,
        dialBackgroundColor: white,
        dialHandColor: yellow,
        dialTextColor: black,
        hourMinuteColor: selection,
        hourMinuteTextColor: black,
        hourMinuteShape: fieldBorder,
        dayPeriodColor: selection,
        dayPeriodTextColor: black,
        dayPeriodBorderSide: const BorderSide(color: black, width: 2),
        entryModeIconColor: black,
        helpTextStyle: NeoBrutalistTheme.labelLarge,
        cancelButtonStyle: actionStyle,
        confirmButtonStyle: confirmStyle,
      ),
    ),
    child: child!,
  );
}
