import 'package:flutter/material.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/theme/neo_brutalist_theme.dart';

class SettingsCloudBackupUpsell extends StatelessWidget {
  const SettingsCloudBackupUpsell({super.key, required this.onUpgrade});

  final VoidCallback onUpgrade;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: NeoCard(
        color: NeoBrutalistTheme.cream,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.lock_outline_rounded,
                    color: NeoBrutalistTheme.black, size: 24),
                const SizedBox(width: 10),
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(l10n.t('cloudBackupUpsellTitle'),
                          style: NeoBrutalistTheme.titleMedium),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: NeoBrutalistTheme.yellow,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: NeoBrutalistTheme.black),
                        ),
                        child: Text(l10n.t('premium'),
                            style: NeoBrutalistTheme.labelSmall),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(l10n.t('cloudBackupUpsellDescription'),
                style: NeoBrutalistTheme.bodyMedium),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: onUpgrade,
              style: FilledButton.styleFrom(
                backgroundColor: NeoBrutalistTheme.yellow,
                foregroundColor: NeoBrutalistTheme.black,
                minimumSize: const Size(0, 44),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                side:
                    const BorderSide(color: NeoBrutalistTheme.black, width: 2),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                textStyle: NeoBrutalistTheme.labelLarge,
              ),
              child:
                  Text(l10n.t('upgradeToPremium'), textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    );
  }
}
