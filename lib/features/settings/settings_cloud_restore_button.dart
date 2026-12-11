import 'package:flutter/material.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/theme/neo_brutalist_theme.dart';

class SettingsCloudRestoreButton extends StatelessWidget {
  const SettingsCloudRestoreButton({
    super.key,
    required this.isPremium,
    required this.onPressed,
  });

  final bool isPremium;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 120),
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: isPremium ? Colors.green : NeoBrutalistTheme.yellow,
          foregroundColor: isPremium ? Colors.white : NeoBrutalistTheme.black,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        ),
        child: isPremium
            ? Text(l10n.t('restoreFromCloud'), textAlign: TextAlign.center)
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock_outline_rounded, size: 16),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(l10n.t('premium'), textAlign: TextAlign.center),
                  ),
                ],
              ),
      ),
    );
  }
}
