import '../../core/models/entities.dart';

bool isRoomAvailable(
  String roomId,
  DateTime checkIn,
  DateTime checkOut,
  Iterable<Booking> bookings,
) {
  return checkIn.isBefore(checkOut) &&
      !bookings.any(
        (booking) =>
            booking.room.id == roomId &&
            booking.status != BookingStatus.cancelled &&
            checkIn.isBefore(booking.checkOut) &&
            booking.checkIn.isBefore(checkOut),
      );
}
