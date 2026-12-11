import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    as fln;
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz;
import '../core/localization/language_preferences.dart';
import '../core/localization/app_localizations.dart';
import '../core/models/entities.dart';
import 'notification_plan.dart';
import '../features/finance/finance_calculations.dart';

class NotificationService {
  final fln.FlutterLocalNotificationsPlugin _notificationsPlugin =
      fln.FlutterLocalNotificationsPlugin();

  Future<void> init() async {
    tz.initializeTimeZones();

    const fln.AndroidInitializationSettings initializationSettingsAndroid =
        fln.AndroidInitializationSettings('@mipmap/ic_launcher');

    const fln.DarwinInitializationSettings initializationSettingsIOS =
        fln.DarwinInitializationSettings(
      requestSoundPermission: false,
      requestBadgePermission: false,
      requestAlertPermission: false,
    );

    const fln.InitializationSettings initializationSettings =
        fln.InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsIOS,
    );

    await _notificationsPlugin.initialize(initializationSettings);
  }

  Future<void> requestPermissions() async {
    await _notificationsPlugin
        .resolvePlatformSpecificImplementation<
            fln.IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );

    await _notificationsPlugin
        .resolvePlatformSpecificImplementation<
            fln.AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  Future<void> scheduleBookingNotifications(
    Booking booking, {
    List<Payment> payments = const [],
  }) async {
    await cancelNotificationsForBooking(booking.id);
    if (booking.status == BookingStatus.cancelled) return;

    final langCode = await LanguagePreferences.loadSelectedLanguage() ?? 'en';
    final l10n = AppLocalizations(Locale(langCode));

    final now = DateTime.now();
    final hold = booking.holdUntil;
    if (booking.status == BookingStatus.reserved &&
        hold != null &&
        hold.isAfter(now)) {
      await _scheduleNotification(
        id: _deadlineId(booking.id, 0),
        title: l10n.t('holdExpired'),
        body: booking.room.name,
        scheduledDate: hold,
      );
    }
    final due = booking.paymentDueAt;
    if (due != null &&
        due.isAfter(now) &&
        outstandingBookingBalance(booking, payments) > 0) {
      await _scheduleNotification(
        id: _deadlineId(booking.id, 1),
        title: l10n.t('paymentDueReminder'),
        body: booking.room.name,
        scheduledDate: due,
      );
    }

    // Check-in Reminder (Day of check-in at 09:00 AM)
    final checkInDate = DateTime(
      booking.checkIn.year,
      booking.checkIn.month,
      booking.checkIn.day,
      9,
      0,
      0,
    );

    if (booking.status == BookingStatus.reserved &&
        booking.holdUntil == null &&
        checkInDate.isAfter(now)) {
      await _scheduleNotification(
        id: booking.id.hashCode,
        title: l10n.tf('checkInReminderTitle', {'guest': booking.guest.name}),
        body: l10n.tf('checkInReminderBody', {'room': booking.room.name}),
        scheduledDate: checkInDate,
      );
    }

    // Check-out Reminder (Day of check-out at 10:00 AM)
    final checkOutDate = DateTime(
      booking.checkOut.year,
      booking.checkOut.month,
      booking.checkOut.day,
      10,
      0,
      0,
    );

    if (booking.status != BookingStatus.checkedOut &&
        booking.holdUntil == null &&
        checkOutDate.isAfter(now)) {
      await _scheduleNotification(
        id: booking.id.hashCode + 1,
        title: l10n.tf('checkOutReminderTitle', {'guest': booking.guest.name}),
        body: l10n.tf('checkOutReminderBody', {'room': booking.room.name}),
        scheduledDate: checkOutDate,
      );
    }
  }

  Future<void> cancelNotificationsForBooking(String bookingId) async {
    await _notificationsPlugin.cancel(bookingId.hashCode);
    await _notificationsPlugin.cancel(bookingId.hashCode + 1);
    await _notificationsPlugin.cancel(_deadlineId(bookingId, 0));
    await _notificationsPlugin.cancel(_deadlineId(bookingId, 1));
  }

  int _deadlineId(String bookingId, int offset) {
    var hash = 0;
    for (final unit in bookingId.codeUnits) {
      hash = (hash * 31 + unit) & 0x1fffffff;
    }
    return 0x40000000 + (hash << 1) + offset;
  }

  Future<void> refreshScheduledNotifications(
    NotificationRefreshPlan plan,
  ) async {
    if (plan.cancelExisting) {
      for (var offset = 0; offset < notificationPlanningWindowDays; offset++) {
        await _notificationsPlugin
            .cancel(dailySummaryNotificationBaseId + offset);
        await _notificationsPlugin
            .cancel(backupReminderNotificationId + offset);
      }
    }

    for (final request in plan.requests) {
      await _scheduleNotification(
        id: request.id,
        title: request.title,
        body: request.body,
        scheduledDate: request.scheduledAt,
      );
    }
  }

  Future<void> _scheduleNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDate,
  }) async {
    await _notificationsPlugin.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.from(scheduledDate, tz.local),
      const fln.NotificationDetails(
        android: fln.AndroidNotificationDetails(
          'booking_reminders',
          'Booking Reminders',
          channelDescription: 'Notifications for check-in and check-out events',
          importance: fln.Importance.max,
          priority: fln.Priority.high,
        ),
        iOS: fln.DarwinNotificationDetails(),
      ),
      // Inexact: exact alarms need a special permission that Android 14+ denies
      // by default, which makes zonedSchedule throw. Has no effect on iOS.
      androidScheduleMode: fln.AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }
}

final notificationServiceProvider = NotificationService();
