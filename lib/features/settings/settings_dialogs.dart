import 'package:flutter/material.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/services/plan_limits.dart';
import '../../core/theme/neo_brutalist_theme.dart';
import '../../services/backup_service.dart';

/// User-facing message for a local backup import, or null when nothing should
/// be shown (the user cancelled the file picker).
String? backupImportMessage(AppLocalizations l10n, BackupImportResult result) {
  switch (result.status) {
    case BackupImportStatus.cancelled:
      return null;
    case BackupImportStatus.imported:
      return l10n.t('dataRestored');
    case BackupImportStatus.invalidFile:
      return l10n.t('secRestoreInvalidFile');
    case BackupImportStatus.unsupportedVersion:
      return l10n.t('secRestoreUnsupportedVersion');
    case BackupImportStatus.exceedsFreePlan:
      if (PlanLimits.freeHasUnlimitedBookings) {
        return l10n.tf('secRestoreExceedsFreeRooms', {
          'rooms': result.roomCount,
          'maxRooms': PlanLimits.freeMaxRooms,
        });
      }
      return l10n.tf('secRestoreExceedsFreePlan', {
        'rooms': result.roomCount,
        'bookings': result.bookingCount,
        'maxRooms': PlanLimits.freeMaxRooms,
        'maxBookings': PlanLimits.freeMaxBookingsTotal,
      });
    case BackupImportStatus.failed:
      return l10n.t('secRestoreFailed');
  }
}

String _normalizeConfirmWord(String value) =>
    value.trim().toUpperCase().replaceAll('İ', 'I');

/// Destructive-action dialog that is only confirmable after typing
/// [confirmWord]. Returns true when confirmed.
Future<bool> showTypedConfirmationDialog(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmWord,
  required String confirmLabel,
}) async {
  final l10n = context.l10n;
  final controller = TextEditingController();
  var isButtonEnabled = false;

  try {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: NeoBrutalistTheme.cream,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: NeoBrutalistTheme.black, width: 3),
          ),
          title: Text(title, style: NeoBrutalistTheme.titleLarge),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(body, style: NeoBrutalistTheme.bodyMedium),
                const SizedBox(height: 16),
                Text(
                  l10n.tf('secTypeToConfirm', {'word': confirmWord}),
                  style: NeoBrutalistTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('typed-confirmation-field'),
                  controller: controller,
                  style: NeoBrutalistTheme.bodyLarge,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    hintText: confirmWord,
                    filled: true,
                    fillColor: NeoBrutalistTheme.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                          color: NeoBrutalistTheme.black, width: 2),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                          color: NeoBrutalistTheme.black, width: 2),
                    ),
                  ),
                  onChanged: (val) {
                    setDialogState(() {
                      isButtonEnabled = _normalizeConfirmWord(val) ==
                          _normalizeConfirmWord(confirmWord);
                    });
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(l10n.t('cancel')),
            ),
            FilledButton(
              key: const Key('typed-confirmation-confirm'),
              style: FilledButton.styleFrom(
                backgroundColor:
                    isButtonEnabled ? Colors.redAccent : Colors.grey,
                foregroundColor: NeoBrutalistTheme.white,
              ),
              onPressed: isButtonEnabled
                  ? () => Navigator.pop(dialogContext, true)
                  : null,
              child: Text(confirmLabel),
            ),
          ],
        ),
      ),
    );
    return confirmed ?? false;
  } finally {
    // Dispose after the dialog route has fully closed.
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
  }
}
