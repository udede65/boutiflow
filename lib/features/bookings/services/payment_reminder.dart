import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/models/entities.dart';
import '../../../core/widgets/share_text.dart';

String formatBookingBalance(
  double amount,
  String currency,
  String languageCode,
) =>
    NumberFormat.simpleCurrency(
      locale: languageCode,
      name: currency,
    ).format(amount);

String paymentReminderText(
  Booking booking,
  double amount,
  String currency,
  AppLocalizations currentLocale,
) {
  final language =
      booking.guest.languageCode.toLowerCase().split(RegExp('[-_]')).first;
  final l10n = supportedLanguageCodes.contains(language)
      ? AppLocalizations(Locale(language))
      : currentLocale;
  final locale = l10n.locale.languageCode;
  final date = DateFormat.yMMMd(locale);
  return l10n.tf('paymentReminderMessage', {
    'guest': booking.guest.name,
    'room': booking.room.name,
    'arrival': date.format(booking.checkIn),
    'departure': date.format(booking.checkOut),
    'amount': formatBookingBalance(amount, currency, locale),
  });
}

Future<void> sharePaymentReminder(
  BuildContext context,
  Booking booking,
  double amount,
  String currency,
) =>
    shareText(
      context,
      paymentReminderText(booking, amount, currency, context.l10n),
    );
