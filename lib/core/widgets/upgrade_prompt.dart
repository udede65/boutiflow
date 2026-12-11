import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Shows upgrade prompt when user hits Free tier limit: explains which limit
/// was reached (when [message] is given) and opens the paywall.
class UpgradePrompt {
  static void show(
    BuildContext context, {
    required String feature,
    String? message,
  }) {
    if (message != null && message.isNotEmpty) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
    context.push('/paywall');
  }
}
