import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:roompilot_flutter/core/localization/app_localizations.dart';
import 'package:roompilot_flutter/features/bookings/data/models/booking_model.dart';
import 'package:roompilot_flutter/features/bookings/data/models/room_model.dart';
import 'package:roompilot_flutter/features/housekeeping/cleaning_list_text.dart';

RoomModel _room(String id, String name,
        [CleaningStatus status = CleaningStatus.clean]) =>
    RoomModel(id: id, userId: 'u', name: name, cleaningStatus: status);

BookingModel _booking(String roomId, DateTime checkIn, DateTime checkOut,
        [BookingStatus status = BookingStatus.confirmed]) =>
    BookingModel(
      id: '$roomId-${checkIn.day}',
      userId: 'u',
      roomId: roomId,
      guestId: 'g',
      checkIn: checkIn,
      checkOut: checkOut,
      totalPrice: 100,
      status: status,
    );

void main() {
  setUpAll(() async {
    await initializeDateFormatting('tr');
    await initializeDateFormatting('en');
  });

  final now = DateTime(2026, 12, 13, 9);

  test('lists dirty rooms, today check-outs and today arrivals', () {
    final text = buildCleaningListText(
      l10n: AppLocalizations(const Locale('tr')),
      now: now,
      rooms: [
        _room('a', 'Bungalov 1'),
        _room('b', 'Bungalov 2', CleaningStatus.dirty),
        _room('c', 'Karavan'),
        _room('d', 'Çadır'),
      ],
      bookings: [
        _booking('a', DateTime(2026, 12, 10), DateTime(2026, 12, 13)),
        _booking('a', DateTime(2026, 12, 13), DateTime(2026, 12, 15)),
        _booking('c', DateTime(2026, 12, 13), DateTime(2026, 12, 14)),
        _booking('d', DateTime(2026, 12, 11), DateTime(2026, 12, 13),
            BookingStatus.cancelled),
      ],
    );
    expect(text, startsWith('🧹 Temizlik listesi · 13 Ara'));
    expect(text,
        contains('• Bungalov 1 — bugün çıkış, ⚡ bugün misafir geliyor'));
    expect(text, contains('• Bungalov 2\n'));
    expect(text, contains('Bugün giriş:\n• Bungalov 1\n• Karavan'));
    expect(text, isNot(contains('Çadır')));
    expect(text, endsWith('BoutiFlow ile gönderildi · boutiflow.com'));
  });

  test('says nothing to clean when every room is ready', () {
    final text = buildCleaningListText(
      l10n: AppLocalizations(const Locale('en')),
      now: now,
      rooms: [_room('a', 'Cabin')],
      bookings: const [],
    );
    expect(text, contains('No rooms to clean today ✅'));
    expect(text, isNot(contains('Check-ins today:')));
  });
}
