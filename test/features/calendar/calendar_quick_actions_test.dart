import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:roompilot_flutter/core/localization/app_localizations.dart';
import 'package:roompilot_flutter/core/models/entities.dart';
import 'package:roompilot_flutter/features/calendar/calendar_grid.dart';
import 'package:roompilot_flutter/features/calendar/calendar_quick_actions.dart';

const _room =
    Room(id: 'r1', name: 'Sea View', capacity: 2, status: RoomStatus.clean);

Booking _booking(BookingStatus status, {String language = 'tr'}) => Booking(
      id: 'b1',
      room: _room,
      guest: Guest(
          id: 'g1', name: 'Ayşe', languageCode: language, phone: '0532 123 45 67'),
      checkIn: DateTime(2027, 7, 12),
      checkOut: DateTime(2027, 7, 15),
      status: status,
    );

Widget _grid({
  required List<Booking> bookings,
  Room room = _room,
  void Function(Booking)? onCheckIn,
  void Function(Booking)? onCheckOut,
  void Function(Booking)? onShare,
  void Function(Room)? onMaintenance,
}) {
  return MaterialApp(
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizationsDelegate(),
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Scaffold(
      body: CalendarGrid(
        rooms: [room],
        bookings: bookings,
        dates: [DateTime(2027, 7, 12), DateTime(2027, 7, 20)],
        currencySymbol: '€',
        onQuickCheckIn: onCheckIn,
        onQuickCheckOut: onCheckOut,
        onShareBooking: onShare,
        onToggleMaintenance: onMaintenance,
      ),
    ),
  );
}

void main() {
  test('WhatsApp message uses the guest language and booking details',
      () async {
    await initializeDateFormatting();
    final message = bookingWhatsAppMessage(
        _booking(BookingStatus.reserved), AppLocalizations(const Locale('en')));
    expect(message, startsWith('Merhaba Ayşe'));
    expect(message, contains('Sea View'));
  });

  test('WhatsApp phone normalisation keeps international numbers', () {
    expect(whatsAppPhoneDigits('+44 7700 900123'), '447700900123');
    expect(whatsAppPhoneDigits('0049 151 2345678'), '491512345678');
    expect(whatsAppPhoneDigits('0532 123 45 67'), '905321234567');
    expect(whatsAppPhoneDigits(''), isNull);
    expect(whatsAppPhoneDigits(null), isNull);
  });

  test('maintenance toggles on and off', () {
    expect(nextMaintenanceStatus(RoomStatus.clean), RoomStatus.maintenance);
    expect(nextMaintenanceStatus(RoomStatus.dirty), RoomStatus.maintenance);
    expect(nextMaintenanceStatus(RoomStatus.maintenance), RoomStatus.clean);
  });

  testWidgets('booking sheet quick actions call their handlers',
      (tester) async {
    Booking? checkedIn;
    Booking? shared;
    await tester.pumpWidget(_grid(
      bookings: [_booking(BookingStatus.reserved)],
      onCheckIn: (b) => checkedIn = b,
      onCheckOut: (_) {},
      onShare: (b) => shared = b,
    ));
    await tester.tap(find.text('Ayşe').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check-In'));
    await tester.pumpAndSettle();
    expect(checkedIn?.id, 'b1');

    await tester.tap(find.text('Ayşe').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share via WhatsApp'));
    await tester.pumpAndSettle();
    expect(shared?.id, 'b1');
  });

  testWidgets('checked-in booking offers quick check-out', (tester) async {
    Booking? checkedOut;
    await tester.pumpWidget(_grid(
      bookings: [_booking(BookingStatus.checkedIn)],
      onCheckIn: (_) {},
      onCheckOut: (b) => checkedOut = b,
    ));
    await tester.tap(find.text('Ayşe').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check-Out'));
    await tester.pumpAndSettle();
    expect(checkedOut?.id, 'b1');
  });

  testWidgets('empty cell can mark and end maintenance', (tester) async {
    Room? toggled;
    await tester.pumpWidget(_grid(
      bookings: const [],
      onMaintenance: (r) => toggled = r,
    ));
    await tester.tap(find.byType(GestureDetector).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark Maintenance'));
    await tester.pumpAndSettle();
    expect(toggled?.id, 'r1');

    await tester.pumpWidget(_grid(
      bookings: const [],
      room: _room.copyWith(status: RoomStatus.maintenance),
      onMaintenance: (r) => toggled = r,
    ));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.build_rounded), findsOneWidget);
    await tester.tap(find.byType(GestureDetector).last);
    await tester.pumpAndSettle();
    expect(find.text('End maintenance'), findsOneWidget);
  });
}
