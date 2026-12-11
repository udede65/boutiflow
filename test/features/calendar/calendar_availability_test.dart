import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/core/models/entities.dart';
import 'package:roompilot_flutter/features/calendar/calendar_availability.dart';

void main() {
  test('allows turnover dates and ignores cancelled and other-space bookings',
      () {
    const room =
        Room(id: 'room', name: 'Cabin', capacity: 2, status: RoomStatus.clean);
    const other =
        Room(id: 'other', name: 'Other', capacity: 2, status: RoomStatus.clean);
    final booking = Booking(
      id: 'booking',
      room: room,
      guest: const Guest(id: 'guest', name: 'Guest', languageCode: 'en'),
      checkIn: DateTime(2027, 7, 12),
      checkOut: DateTime(2027, 7, 15),
    );
    final bookings = [
      booking,
      booking.copyWith(
        id: 'cancelled',
        status: BookingStatus.cancelled,
        checkIn: DateTime(2027, 7, 15),
        checkOut: DateTime(2027, 7, 16),
      ),
      booking.copyWith(
        id: 'other-booking',
        room: other,
        checkIn: DateTime(2027, 7, 15),
        checkOut: DateTime(2027, 7, 16),
      ),
    ];

    expect(
        isRoomAvailable(
            room.id, DateTime(2027, 7, 15), DateTime(2027, 7, 16), bookings),
        isTrue);
    expect(
        isRoomAvailable(
            room.id, DateTime(2027, 7, 14), DateTime(2027, 7, 16), bookings),
        isFalse);
    expect(
        isRoomAvailable(
            room.id, DateTime(2027, 7, 15), DateTime(2027, 7, 15), bookings),
        isFalse);
  });
}
