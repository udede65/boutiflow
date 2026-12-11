import 'package:flutter/material.dart';
import '../../core/theme/picker_theme.dart';

Future<DateTime?> showGuestBirthDatePicker(
  BuildContext context,
  DateTime? birthDate,
) {
  return showDatePicker(
    context: context,
    initialDate: birthDate ?? DateTime(2000),
    firstDate: DateTime(1900),
    lastDate: DateTime.now(),
    builder: buildBoutiFlowPicker,
  );
}
