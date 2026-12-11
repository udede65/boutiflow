import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/core/models/entities.dart' as model;
import 'package:roompilot_flutter/data/database.dart';
import 'package:roompilot_flutter/services/boutiflow_service.dart';

void main() {
  test('booking deadlines survive a database round trip and can be removed',
      () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final service = BoutiFlowService(db);
    final holdUntil = DateTime(2030, 5, 6, 13);
    final paymentDue = DateTime(2030, 5, 7, 9);

    await db
        .into(db.hotels)
        .insert(HotelsCompanion.insert(id: 'h', name: 'Test'));
    await db
        .into(db.rooms)
        .insert(RoomsCompanion.insert(id: 'r', hotelId: 'h', name: 'Cabin'));
    await db
        .into(db.guests)
        .insert(GuestsCompanion.insert(id: 'g', hotelId: 'h', name: 'Guest'));
    await service.createBooking(
      id: 'b',
      hotelId: 'h',
      roomId: 'r',
      guestId: 'g',
      checkIn: DateTime(2030, 5, 8),
      checkOut: DateTime(2030, 5, 9),
      holdUntil: holdUntil,
      paymentDueAt: paymentDue,
      scheduleNotifications: false,
    );
    final booking = (await service.fetchBookings('h')).single;
    expect(booking.holdUntil, holdUntil);
    expect(booking.paymentDueAt, paymentDue);

    await service.updateBooking(booking.copyWith(
      status: model.BookingStatus.checkedIn,
      clearPaymentDue: true,
    ));
    final updated = (await service.fetchBookings('h')).single;
    expect(updated.holdUntil, isNull);
    expect(updated.paymentDueAt, isNull);
  });
}
