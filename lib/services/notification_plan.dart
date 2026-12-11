import 'package:flutter/widgets.dart';

import '../core/localization/app_localizations.dart';
import '../core/models/entities.dart';

const dailySummaryNotificationBaseId = 810000;
const backupReminderNotificationId = 820000;
const notificationPlanningWindowDays = 14;

class ScheduledNotificationRequest {
  const ScheduledNotificationRequest({
    required this.id,
    required this.title,
    required this.body,
    required this.scheduledAt,
  });

  final int id;
  final String title;
  final String body;
  final DateTime scheduledAt;
}

class NotificationRefreshPlan {
  const NotificationRefreshPlan({
    required this.cancelExisting,
    required this.requests,
  });

  final bool cancelExisting;
  final List<ScheduledNotificationRequest> requests;
}

NotificationRefreshPlan buildNotificationRefreshPlan({
  required List<Booking> bookings,
  required DateTime now,
  required String languageCode,
  required bool dailyBookingNotificationsEnabled,
  required bool backupRemindersEnabled,
  required DateTime? lastBackupAt,
  required bool isPremium,
}) {
  final requests = <ScheduledNotificationRequest>[
    if (dailyBookingNotificationsEnabled)
      ...buildDailyBookingSummaryRequests(
        bookings: bookings,
        now: now,
        languageCode: languageCode,
      ),
    if (backupRemindersEnabled)
      ...buildWeeklyBackupReminderRequests(
        now: now,
        languageCode: languageCode,
        enabled: true,
        lastBackupAt: lastBackupAt,
        isPremium: isPremium,
      ),
  ];

  return NotificationRefreshPlan(cancelExisting: true, requests: requests);
}

List<ScheduledNotificationRequest> buildDailyBookingSummaryRequests({
  required List<Booking> bookings,
  required DateTime now,
  required String languageCode,
}) {
  final l10n = AppLocalizations(Locale(_safeLanguageCode(languageCode)));
  final start = _startOfDay(now);
  final requests = <ScheduledNotificationRequest>[];

  for (var offset = 0; offset < notificationPlanningWindowDays; offset++) {
    final day = start.add(Duration(days: offset));
    final scheduledAt = DateTime(day.year, day.month, day.day, 9);
    if (!scheduledAt.isAfter(now)) continue;

    final checkIns = bookings
        .where((booking) =>
            booking.status != BookingStatus.cancelled &&
            booking.holdUntil == null &&
            _isSameDay(booking.checkIn, day))
        .length;
    final checkOuts = bookings
        .where((booking) =>
            booking.status != BookingStatus.cancelled &&
            booking.holdUntil == null &&
            _isSameDay(booking.checkOut, day))
        .length;

    if (checkIns == 0 && checkOuts == 0) continue;

    requests.add(
      ScheduledNotificationRequest(
        id: dailySummaryNotificationBaseId + offset,
        title: l10n.t('dailyBookingNotificationTitle'),
        body: l10n.tf('dailyBookingNotificationBody', {
          'checkIns': checkIns,
          'checkOuts': checkOuts,
        }),
        scheduledAt: scheduledAt,
      ),
    );
  }

  return requests;
}

ScheduledNotificationRequest? buildBackupReminderRequest({
  required DateTime now,
  required String languageCode,
  required bool enabled,
  required DateTime? lastBackupAt,
  required bool isPremium,
}) {
  final requests = buildWeeklyBackupReminderRequests(
    now: now,
    languageCode: languageCode,
    enabled: enabled,
    lastBackupAt: lastBackupAt,
    isPremium: isPremium,
  );
  return requests.isEmpty ? null : requests.first;
}

List<ScheduledNotificationRequest> buildWeeklyBackupReminderRequests({
  required DateTime now,
  required String languageCode,
  required bool enabled,
  required DateTime? lastBackupAt,
  required bool isPremium,
}) {
  if (!enabled) return const [];
  final windowEnd =
      now.add(const Duration(days: notificationPlanningWindowDays));
  var scheduledAt = _nextWeeklyBackupTime(now, lastBackupAt);
  final requests = <ScheduledNotificationRequest>[];

  final lang = _safeLanguageCode(languageCode);

  while (!scheduledAt.isAfter(windowEnd)) {
    requests.add(
      ScheduledNotificationRequest(
        id: backupReminderNotificationId + requests.length,
        title: _getBackupNotificationTitle(lang, isPremium),
        body: _getBackupNotificationBody(lang, isPremium),
        scheduledAt: scheduledAt,
      ),
    );
    scheduledAt = scheduledAt.add(const Duration(days: 7));
  }

  return requests;
}

String _getBackupNotificationTitle(String langCode, bool isPremium) {
  if (isPremium) {
    switch (langCode) {
      case 'tr': return 'Yedekleme Hatırlatması';
      case 'de': return 'Backup-Erinnerung';
      case 'ru': return 'Резервное копирование';
      case 'fr': return 'Rappel de sauvegarde';
      case 'es': return 'Recordatorio de respaldo';
      case 'uk': return 'Нагадування про резервну копію';
      default: return 'Backup Reminder';
    }
  } else {
    switch (langCode) {
      case 'tr': return 'Verilerinizi yedeklediniz mi?';
      case 'de': return 'Haben Sie Ihre Daten gesichert?';
      case 'ru': return 'Вы резервировали данные?';
      case 'fr': return 'Avez-vous sauvegardé vos données ?';
      case 'es': return '¿Copia de seguridad realizada?';
      case 'uk': return 'Ви створили резервну копію даних?';
      default: return 'Did you back up your data?';
    }
  }
}

String _getBackupNotificationBody(String langCode, bool isPremium) {
  if (isPremium) {
    switch (langCode) {
      case 'tr': return 'Verileriniz premium kapsamında otomatik olarak bulut sunucularımıza yedeklenmektedir. Son yedekleme durumunuzu kontrol etmek için tıklayın.';
      case 'de': return 'Ihre Daten werden unter Premium automatisch auf unseren Cloud-Servern gesichert. Klicken Sie, um den Backup-Status zu prüfen.';
      case 'ru': return 'Ваши данные автоматически копируются в облако в тарифе Premium. Нажмите, чтобы проверить статус копирования.';
      case 'fr': return 'Vos données sont automatiquement sauvegardées sur nos serveurs cloud en premium. Cliquez pour vérifier l\'état.';
      case 'es': return 'Sus datos se respaldan automáticamente en nuestros servidores en la nube con premium. Haga clic para verificar el estado.';
      case 'uk': return 'З Premium ваші дані автоматично зберігаються на наших хмарних серверах. Натисніть, щоб перевірити стан резервного копіювання.';
      default: return 'Your data is automatically backed up to our cloud servers under premium. Click to check your backup status.';
    }
  } else {
    switch (langCode) {
      case 'tr': return 'Uygulamayı silerseniz oda, rezervasyon ve gelir-gider verileriniz kalıcı olarak kaybolur! Verilerinizi buluta yedeklemek için Premium\'a yükseltin.';
      case 'de': return 'Wenn Sie die App löschen, gehen Ihre Zimmer-, Buchungs- und Finanzdaten verloren! Upgrade auf Premium für Cloud-Backup.';
      case 'ru': return 'При удалении приложения все данные комнат, броней и финансов будут утеряны! Перейдите на Premium для резервного копирования в облако.';
      case 'fr': return 'Si vous supprimez l\'application, toutes vos données de chambres, réservations et finances seront perdues ! Passez à Premium.';
      case 'es': return '¡Si elimina la aplicación, sus datos de habitaciones, reservas y finanzas se perderán! Mejore a Premium para copia de seguridad.';
      case 'uk': return 'Якщо видалити застосунок, дані про номери, бронювання та фінанси буде втрачено назавжди! Перейдіть на Premium, щоб зберігати резервну копію в хмарі.';
      default: return 'If you delete the app, your rooms, bookings, and finance data will be permanently lost! Upgrade to Premium to backup to cloud.';
    }
  }
}

DateTime _nextWeeklyBackupTime(DateTime now, DateTime? lastBackupAt) {
  final targetWeekday = lastBackupAt?.weekday ?? DateTime.monday;
  var daysUntilTarget = targetWeekday - now.weekday;
  if (daysUntilTarget < 0) daysUntilTarget += 7;

  var targetDay = now.add(Duration(days: daysUntilTarget));
  var next = DateTime(targetDay.year, targetDay.month, targetDay.day, 9, 15);
  if (!next.isAfter(now)) {
    targetDay = targetDay.add(const Duration(days: 7));
    next = DateTime(targetDay.year, targetDay.month, targetDay.day, 9, 15);
  }

  if (lastBackupAt != null) {
    final earliest = DateTime(
      lastBackupAt.year,
      lastBackupAt.month,
      lastBackupAt.day,
      9,
      15,
    ).add(const Duration(days: 7));
    while (next.isBefore(earliest) || !next.isAfter(now)) {
      next = next.add(const Duration(days: 7));
    }
  }

  return next;
}

DateTime _startOfDay(DateTime value) =>
    DateTime(value.year, value.month, value.day);

bool _isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _safeLanguageCode(String languageCode) {
  if (supportedLanguageCodes.contains(languageCode)) return languageCode;
  return 'en';
}
