import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../localization/app_localizations.dart';

Future<void> shareText(BuildContext context, String text) async {
  final box = context.findRenderObject();
  final origin = box is RenderBox && box.hasSize
      ? box.localToGlobal(Offset.zero) & box.size
      : null;
  try {
    await SharePlus.instance.share(
      ShareParams(text: text, sharePositionOrigin: origin),
    );
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.t('shareFailed'))),
      );
    }
  }
}
