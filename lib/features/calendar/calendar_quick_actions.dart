import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/models/entities.dart';

/// Booking confirmation text for WhatsApp, written in the guest's language
/// when the app supports it (same rule as payment reminders).
String bookingWhatsAppMessage(Booking booking, AppLocalizations current) {
  final language =
      booking.guest.languageCode.toLowerCase().split(RegExp('[-_]')).first;
  final l10n = supportedLanguageCodes.contains(language)
      ? AppLocalizations(Locale(language))
      : current;
  final locale = l10n.locale.languageCode;
  final date = booking.isHourly
      ? DateFormat.yMMMd(locale).add_Hm()
      : DateFormat.yMMMd(locale);
  return l10n.tf('whatsappBookingMessage', {
    'guestName': booking.guest.name,
    'roomName': booking.room.name,
    'checkIn': date.format(booking.checkIn),
    'checkOut': date.format(booking.checkOut),
  });
}

/// wa.me needs the number in international format without `+`. Numbers that
/// already carry a country code are kept as-is; national numbers fall back to
/// the app's historical default handling.
String? whatsAppPhoneDigits(String? raw, {String defaultCountryCode = '90'}) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  var digits = trimmed.replaceAll(RegExp(r'\D'), '');
  if (trimmed.startsWith('+')) {
    return digits.length >= 8 ? digits : null;
  }
  if (digits.startsWith('00')) {
    digits = digits.substring(2);
    return digits.length >= 8 ? digits : null;
  }
  if (digits.startsWith('0')) digits = digits.substring(1);
  if (digits.length == 10) digits = '$defaultCountryCode$digits';
  return digits.length >= 10 ? digits : null;
}

/// Room status after toggling maintenance from the calendar.
RoomStatus nextMaintenanceStatus(RoomStatus current) =>
    current == RoomStatus.maintenance
        ? RoomStatus.clean
        : RoomStatus.maintenance;
