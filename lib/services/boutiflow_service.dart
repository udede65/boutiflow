import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:drift/drift.dart';
import '../core/models/entities.dart' as entities;
import '../features/finance/finance_calculations.dart';
import '../features/reports/report_metrics.dart';
import '../data/database.dart';
import 'notification_service.dart';
import 'booking_deletion_store.dart';
import 'ical_import_service.dart' show isCalendarBlock;

class BoutiFlowService {
  final AppDatabase db;
  static const _incomeCategoryPrefix = 'income:';

  BoutiFlowService(this.db);

  Future<entities.DashboardSummary> fetchDashboard(String hotelId) async {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final todayEnd = todayStart.add(const Duration(days: 1));
    final confirmed = db.bookings.status.equals('cancelled').not() &
        db.bookings.holdUntil.isNull();

    // Fetch today's check-ins (filtered by hotelId)
    final checkInsQuery = db.select(db.bookings).join([
      innerJoin(db.rooms, db.rooms.id.equalsExp(db.bookings.roomId)),
      innerJoin(db.guests, db.guests.id.equalsExp(db.bookings.guestId)),
    ])
      ..where(
        db.bookings.hotelId.equals(hotelId) &
            db.bookings.checkIn.isBiggerOrEqualValue(todayStart) &
            db.bookings.checkIn.isSmallerThanValue(todayEnd) &
            confirmed,
      );

    final checkInsRows = await checkInsQuery.get();
    final checkIns = checkInsRows.map((row) => _mapBooking(row)).toList();

    // Fetch today's check-outs (filtered by hotelId)
    final checkOutsQuery = db.select(db.bookings).join([
      innerJoin(db.rooms, db.rooms.id.equalsExp(db.bookings.roomId)),
      innerJoin(db.guests, db.guests.id.equalsExp(db.bookings.guestId)),
    ])
      ..where(
        db.bookings.hotelId.equals(hotelId) &
            db.bookings.checkOut.isBiggerOrEqualValue(todayStart) &
            db.bookings.checkOut.isSmallerThanValue(todayEnd) &
            confirmed,
      );

    final checkOutsRows = await checkOutsQuery.get();
    final checkOuts = checkOutsRows.map((row) => _mapBooking(row)).toList();

    // Calculate occupancy (filtered by hotelId)
    final totalRooms = (await (db.select(db.rooms)
              ..where((t) => t.hotelId.equals(hotelId)))
            .get())
        .length;
    final activeBookings = await (db.select(db.bookings)
          ..where((t) =>
              t.hotelId.equals(hotelId) &
              t.checkIn.isSmallerOrEqualValue(now) &
              t.checkOut.isBiggerThanValue(now) &
              t.status.equals('cancelled').not() &
              t.status.equals('checkedOut').not() &
              (t.holdUntil.isNull() | t.holdUntil.isBiggerThanValue(now))))
        .get();

    // Distinct rooms, so overlapping rows can never push occupancy past 100%.
    final occupiedRooms = activeBookings.map((b) => b.roomId).toSet().length;
    final occupancy = totalRooms > 0
        ? (occupiedRooms / totalRooms * 100).clamp(0.0, 100.0).toDouble()
        : 0.0;

    // Fetch upcoming bookings (filtered by hotelId)
    final upcomingQuery = db.select(db.bookings).join([
      innerJoin(db.rooms, db.rooms.id.equalsExp(db.bookings.roomId)),
      innerJoin(db.guests, db.guests.id.equalsExp(db.bookings.guestId)),
    ])
      ..where(
        db.bookings.hotelId.equals(hotelId) &
            db.bookings.checkIn.isBiggerThanValue(now) &
            confirmed,
      )
      ..orderBy([OrderingTerm(expression: db.bookings.checkIn)]);

    final upcomingRows = await upcomingQuery.get();
    final upcoming = upcomingRows.map((row) => _mapBooking(row)).toList();

    return entities.DashboardSummary(
      todayCheckIns: checkIns,
      todayCheckOuts: checkOuts,
      occupancy: occupancy,
      upcoming: upcoming,
    );
  }

  Future<List<entities.Booking>> fetchBookings(String hotelId) async {
    final query = db.select(db.bookings).join([
      innerJoin(db.rooms, db.rooms.id.equalsExp(db.bookings.roomId)),
      innerJoin(db.guests, db.guests.id.equalsExp(db.bookings.guestId)),
    ])
      ..where(db.bookings.hotelId.equals(hotelId) &
          db.bookings.status.equals('cancelled').not());

    final rows = await query.get();
    return rows.map((row) => _mapBooking(row)).toList();
  }

  Future<List<entities.Guest>> fetchGuests(String hotelId) async {
    final guests = await (db.select(db.guests)
          ..where((t) => t.hotelId.equals(hotelId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
    return guests
        .map((g) => entities.Guest(
              id: g.id,
              name: g.name,
              languageCode: g.language ?? 'en',
              email: g.email,
              phone: g.phone,
              isBanned: g.isBanned,
              notes: g.notes,
              visitCount: g.visitCount,
              totalSpent: g.totalSpent,
              identityNo: g.identityNo,
              birthDate: g.birthDate,
              gender: g.gender,
            ))
        .toList();
  }

  Future<List<entities.Room>> fetchRooms(String hotelId) async {
    final query = db.select(db.rooms).join([
      leftOuterJoin(
          db.roomTypes, db.roomTypes.id.equalsExp(db.rooms.roomTypeId)),
    ])
      ..where(db.rooms.hotelId.equals(hotelId));

    final rows = await query.get();

    return rows.map((row) {
      final room = row.readTable(db.rooms);
      final type = row.readTableOrNull(db.roomTypes);

      return entities.Room(
        id: room.id,
        name: room.name,
        capacity: room.capacity,
        status: entities.RoomStatus.values.firstWhere(
            (e) => e.name == room.status,
            orElse: () => entities.RoomStatus.clean),
        sortOrder: room.sortOrder,
        updatedAt: room.updatedAt,
        isCaravan: room.isCaravan,
        licensePlate: room.licensePlate,
        type: type != null
            ? entities.RoomType(
                id: type.id,
                name: type.name,
                price: type.price,
                description: type.description,
              )
            : null,
      );
    }).toList();
  }

  // Helper to map joined rows to Booking entity
  entities.Booking _mapBooking(TypedResult row) {
    final booking = row.readTable(db.bookings);
    final room = row.readTable(db.rooms);
    final guest = row.readTable(db.guests);

    return entities.Booking(
      id: booking.id,
      room: entities.Room(
        id: room.id,
        name: room.name,
        capacity: room.capacity,
        status: entities.RoomStatus.values.firstWhere(
            (e) => e.name == room.status,
            orElse: () => entities.RoomStatus.clean),
        sortOrder: room.sortOrder,
        isCaravan: room.isCaravan,
        licensePlate: room.licensePlate,
      ),
      guest: entities.Guest(
        id: guest.id,
        name: guest.name,
        languageCode: guest.language ?? 'en',
        email: guest.email,
        phone: guest.phone,
        isBanned: guest.isBanned,
        notes: guest.notes,
        visitCount: guest.visitCount,
        totalSpent: guest.totalSpent,
        identityNo: guest.identityNo,
        birthDate: guest.birthDate,
        gender: guest.gender,
      ),
      checkIn: booking.checkIn,
      checkOut: booking.checkOut,
      status: _mapStatus(booking.status),
      paymentStatus: _mapPaymentStatus(booking.paymentStatus),
      priceTotal: booking.priceTotal ?? 0.0,
      source: booking.source,
      isHourly: booking.isHourly,
      updatedAt: booking.updatedAt,
      odometerStart: booking.odometerStart,
      odometerEnd: booking.odometerEnd,
      fuelLevel: booking.fuelLevel,
      fuelLevelReturn: booking.fuelLevelReturn,
      depositAmount: booking.depositAmount,
      deliveryLocation: booking.deliveryLocation,
      returnLocation: booking.returnLocation,
      holdUntil: booking.holdUntil,
      paymentDueAt: booking.paymentDueAt,
    );
  }

  entities.BookingStatus _mapStatus(String status) {
    return entities.BookingStatus.values.firstWhere(
      (e) => e.name == status,
      orElse: () => entities.BookingStatus.reserved,
    );
  }

  entities.PaymentStatus _mapPaymentStatus(String status) {
    return entities.PaymentStatus.values.firstWhere(
      (e) => e.name == status,
      orElse: () => entities.PaymentStatus.unpaid,
    );
  }

  // ... (enums mapping remains same)

  Future<List<entities.MessageTemplate>> fetchTemplates() async {
    final templates = await db.select(db.messageTemplates).get();
    return templates
        .map((t) => entities.MessageTemplate(
              id: t.id,
              code: t.code,
              title: t.title,
              body: t.body,
              language: t.language,
              isCustom: t.isCustom,
            ))
        .toList();
  }

  Future<void> createTemplate({
    required String hotelId,
    required String title,
    required String body,
    required String language,
  }) async {
    await db.into(db.messageTemplates).insert(MessageTemplatesCompanion.insert(
          id: _uuid(),
          hotelId: Value(hotelId),
          code: 'custom_${DateTime.now().millisecondsSinceEpoch}',
          language: language,
          title: title,
          body: body,
          isCustom: const Value(true),
        ));
  }

  Future<void> updateTemplate(entities.MessageTemplate template) async {
    await (db.update(db.messageTemplates)
          ..where((t) => t.id.equals(template.id)))
        .write(
      MessageTemplatesCompanion(
        title: Value(template.title),
        body: Value(template.body),
        language: Value(template.language),
      ),
    );
  }

  Future<void> deleteTemplate(String templateId) async {
    await (db.delete(db.messageTemplates)
          ..where((t) => t.id.equals(templateId)))
        .go();
  }

  Future<List<entities.MessageLogEntry>> fetchMessageLogs() async {
    final query = db.select(db.messagesLog).join([
      leftOuterJoin(db.guests, db.guests.id.equalsExp(db.messagesLog.guestId)),
    ]);

    final rows = await query.get();

    return rows.map((row) {
      final log = row.readTable(db.messagesLog);
      final guest = row.readTableOrNull(db.guests);

      return entities.MessageLogEntry(
        id: log.id,
        receiver: guest?.name ?? 'Unknown Guest',
        languageCode: log.language,
        preview: log.renderedBody,
        sentAt: log.createdAt,
      );
    }).toList();
  }

  Future<entities.ReportSummary> fetchReports(
    String hotelId, {
    FinanceDateRange? range,
    DateTime? now,
  }) async {
    final clock = now ?? DateTime.now();
    // Without an explicit range every metric uses the current month.
    final start = range?.start ?? DateTime(clock.year, clock.month, 1);
    final endExclusive =
        range?.endExclusive ?? DateTime(clock.year, clock.month + 1, 1);
    bool inPeriod(DateTime value) =>
        !value.isBefore(start) && value.isBefore(endExclusive);

    // 1. Fetch Rooms & Housekeeping Status
    final rooms = await (db.select(db.rooms)
          ..where((t) => t.hotelId.equals(hotelId)))
        .get();
    final totalRooms = rooms.length;
    final roomIds = rooms.map((r) => r.id).toSet();

    final Map<String, int> housekeepingStatusCounts = {
      'clean': 0,
      'dirty': 0,
      'maintenance': 0,
    };
    for (final room in rooms) {
      final status = room.status;
      housekeepingStatusCounts[status] = (housekeepingStatusCounts[status] ?? 0) + 1;
    }

    // 2. All non-cancelled bookings of the hotel with room type and guest.
    final bookingRows = await (db.select(db.bookings).join([
      innerJoin(db.rooms, db.rooms.id.equalsExp(db.bookings.roomId)),
      leftOuterJoin(db.roomTypes, db.roomTypes.id.equalsExp(db.rooms.roomTypeId)),
      leftOuterJoin(db.guests, db.guests.id.equalsExp(db.bookings.guestId)),
    ])
          ..where(db.bookings.hotelId.equals(hotelId) &
              db.bookings.status.equals('cancelled').not()))
        .get();

    final entries = <({
      Booking booking,
      Room room,
      RoomType? roomType,
      bool isBlock,
      ReportStay stay,
    })>[];
    for (final row in bookingRows) {
      final booking = row.readTable(db.bookings);
      // Expired provisional holds no longer hold the room.
      if (isExpiredHold(booking.holdUntil, clock)) continue;
      entries.add((
        booking: booking,
        room: row.readTable(db.rooms),
        roomType: row.readTableOrNull(db.roomTypes),
        isBlock: isCalendarBlock(
          source: booking.source,
          priceTotal: booking.priceTotal,
          guestName: row.readTableOrNull(db.guests)?.name,
        ),
        stay: ReportStay(
          roomId: booking.roomId,
          checkIn: booking.checkIn,
          checkOut: booking.checkOut,
          isHourly: booking.isHourly,
          priceTotal: booking.priceTotal,
        ),
      ));
    }

    // Real reservations (iCal "Not available" blocks only affect occupancy).
    final reservations = entries.where((e) => !e.isBlock).toList();
    // Reservations arriving in the period drive counts, sources and ALOS.
    final periodBookings =
        reservations.where((e) => inPeriod(e.booking.checkIn)).toList();
    // Priced reservations with nights inside the period drive revenue.
    final revenueStays = reservations
        .where((e) => e.stay.isPriced && e.stay.unitsInRange(start, endExclusive) > 0)
        .toList();

    // 3. Total Bookings count in period (same basis as the reports screen).
    final allBookingsCount = periodBookings.length;

    // 4. Payments for the period (cash basis, used for guest spend)
    final paymentsQuery = db.select(db.payments).join([
      innerJoin(db.bookings, db.bookings.id.equalsExp(db.payments.bookingId)),
    ])..where(db.bookings.hotelId.equals(hotelId) &
        db.bookings.status.equals('cancelled').not() &
        db.payments.date.isBiggerOrEqualValue(start) &
        db.payments.date.isSmallerThanValue(endExclusive));
    final paymentsRows = await paymentsQuery.get();

    // 5. Guests & CRM Loyalty in period
    final allGuests = await (db.select(db.guests)
          ..where((t) => t.hotelId.equals(hotelId)))
        .get();

    final guestStats = <String, ({int count, double spent})>{};
    for (final e in periodBookings) {
      final current = guestStats[e.booking.guestId] ?? (count: 0, spent: 0.0);
      guestStats[e.booking.guestId] = (
        count: current.count + 1,
        spent: current.spent,
      );
    }
    final blockBookingIds = {
      for (final e in entries.where((e) => e.isBlock)) e.booking.id,
    };
    for (final row in paymentsRows) {
      final payment = row.readTable(db.payments);
      final booking = row.readTable(db.bookings);
      if (blockBookingIds.contains(booking.id)) continue;
      final current = guestStats[booking.guestId] ?? (count: 0, spent: 0.0);
      final amount = payment.type.toLowerCase() == 'refund' ? -payment.amount : payment.amount;
      guestStats[booking.guestId] = (
        count: current.count,
        spent: current.spent + amount,
      );
    }

    final topGuests = allGuests
        .where((g) => guestStats.containsKey(g.id))
        .map((g) {
          final stats = guestStats[g.id]!;
          return entities.Guest(
            id: g.id,
            name: g.name,
            languageCode: g.language ?? 'en',
            email: g.email,
            phone: g.phone,
            visitCount: stats.count,
            totalSpent: stats.spent,
            isBanned: g.isBanned,
            updatedAt: g.updatedAt,
          );
        })
        .toList();

    topGuests.sort((a, b) => b.totalSpent.compareTo(a.totalSpent));
    final limitedTopGuests = topGuests.take(5).toList();

    // Repeat guests: among guests staying in the period, the share who also
    // have an earlier stay (any reservation arriving before their latest one
    // in the period).
    final periodGuestIds = periodBookings.map((e) => e.booking.guestId).toSet();
    final staysBeforePeriodEnd = <String, int>{};
    for (final e in reservations) {
      if (e.booking.checkIn.isBefore(endExclusive)) {
        staysBeforePeriodEnd[e.booking.guestId] =
            (staysBeforePeriodEnd[e.booking.guestId] ?? 0) + 1;
      }
    }
    final repeatGuestsCount = periodGuestIds
        .where((id) => (staysBeforePeriodEnd[id] ?? 0) > 1)
        .length;
    final repeatGuestRatio = periodGuestIds.isNotEmpty
        ? (repeatGuestsCount / periodGuestIds.length) * 100.0
        : 0.0;

    // 6. Occupancy Series (last 7 days of the range): distinct rooms per
    // calendar night, blocks included because they make the room unavailable.
    final referenceDate = reportDateOnly(range != null
        ? range.endExclusive.subtract(const Duration(hours: 12))
        : clock);
    final seriesDays = [
      for (int i = 6; i >= 0; i--)
        DateTime(referenceDate.year, referenceDate.month, referenceDate.day - i),
    ];
    final occupancySeries = dailyOccupancy(
      entries.map((e) => e.stay),
      totalRooms: totalRooms,
      days: seriesDays,
      roomIds: roomIds,
    );

    // 7. Booking Sources & Channel / Room Type Revenue. Counts use arrivals in
    // the period; revenue is the pro-rata share of nights inside the period.
    final Map<String, int> bookingSources = {};
    for (final e in periodBookings) {
      bookingSources[e.booking.source] = (bookingSources[e.booking.source] ?? 0) + 1;
    }

    final Map<String, double> channelRevenue = {};
    final Map<String, double> revenueByRoomType = {};
    double totalRevenue = 0;
    int soldRoomNights = 0;
    for (final e in revenueStays) {
      final revenue = e.stay.revenueInRange(start, endExclusive);
      totalRevenue += revenue;
      soldRoomNights += e.stay.unitsInRange(start, endExclusive);
      final source = e.booking.source;
      channelRevenue[source] = (channelRevenue[source] ?? 0.0) + revenue;
      final typeName = e.roomType?.name ?? unassignedRoomTypeReportKey;
      revenueByRoomType[typeName] = (revenueByRoomType[typeName] ?? 0.0) + revenue;
    }

    // 8. Room Service Orders & Revenue Metrics
    final roomServiceOrdersQuery = db.select(db.roomServiceOrders)
      ..where((t) => t.hotelId.equals(hotelId) & t.status.equals('delivered'));
    if (range != null) {
      roomServiceOrdersQuery.where((t) => t.createdAt.isBiggerOrEqualValue(start) & t.createdAt.isSmallerThanValue(endExclusive));
    }
    final roomServiceOrders = await roomServiceOrdersQuery.get();

    double roomServiceTotal = 0.0;
    final Map<String, int> topSellingItems = {};
    for (final order in roomServiceOrders) {
      roomServiceTotal += (order.price * order.quantity);
      topSellingItems[order.itemName] = (topSellingItems[order.itemName] ?? 0) + order.quantity;
    }

    // 9. ALOS (arrivals in period, calendar nights), ADR (priced room-nights
    // inside the period only) and RevPAR (room revenue / available room-nights).
    final totalStayNights =
        periodBookings.fold<int>(0, (sum, e) => sum + e.stay.units);
    final averageLengthOfStay = periodBookings.isNotEmpty
        ? totalStayNights / periodBookings.length
        : 0.0;

    final adr = soldRoomNights > 0 ? totalRevenue / soldRoomNights : 0.0;

    final days = calendarDaysBetween(start, endExclusive);
    final revPar = (totalRooms > 0 && days > 0) ? totalRevenue / (totalRooms * days) : 0.0;

    // 10. WhatsApp Messages Log Metrics
    final messagesQuery = db.select(db.messagesLog)
      ..where((t) => t.hotelId.equals(hotelId));
    if (range != null) {
      messagesQuery.where((t) => t.createdAt.isBiggerOrEqualValue(start) & t.createdAt.isSmallerThanValue(endExclusive));
    }
    final messages = await messagesQuery.get();
    final messagesSentCount = messages.length;

    // 11. Caravan Odometer & Fuel Distribution Metrics
    double distanceTraveledTotal = 0.0;
    final Map<String, int> fuelLevelReturnDistribution = {};

    for (final e in periodBookings.where((e) => e.room.isCaravan)) {
      final booking = e.booking;
      if (booking.odometerStart != null && booking.odometerEnd != null) {
        final diff = booking.odometerEnd! - booking.odometerStart!;
        if (diff > 0) {
          distanceTraveledTotal += diff;
        }
      }
      // Only returned caravans have a meaningful return fuel level.
      final fuel = booking.fuelLevelReturn;
      if (booking.status == 'checkedOut' && fuel != null && fuel.trim().isNotEmpty) {
        final key = normalizeFuelLevel(fuel);
        fuelLevelReturnDistribution[key] = (fuelLevelReturnDistribution[key] ?? 0) + 1;
      }
    }

    return entities.ReportSummary(
      totalBookings: allBookingsCount,
      totalRevenue: totalRevenue,
      occupancySeries: occupancySeries,
      topGuests: limitedTopGuests,
      monthlyRevenue: {}, // Placeholder
      bookingSources: bookingSources,
      revenueByRoomType: revenueByRoomType,
      averageLengthOfStay: averageLengthOfStay,
      adr: adr,
      revPar: revPar,
      repeatGuestRatio: repeatGuestRatio,
      channelRevenue: channelRevenue,
      roomServiceTotal: roomServiceTotal,
      topSellingItems: topSellingItems,
      housekeepingStatusCounts: housekeepingStatusCounts,
      messagesSentCount: messagesSentCount,
      distanceTraveledTotal: distanceTraveledTotal,
      fuelLevelReturnDistribution: fuelLevelReturnDistribution,
    );
  }

  Future<void> createGuest({
    required String hotelId,
    String? id,
    required String name,
    required String languageCode,
    String? email,
    String? phone,
    String? notes,
    String? identityNo,
    DateTime? birthDate,
    String? gender,
  }) async {
    await db.into(db.guests).insert(GuestsCompanion.insert(
          id: id ?? _uuid(),
          hotelId: hotelId,
          name: name,
          language: Value(languageCode),
          email: Value(email),
          phone: Value(phone),
          identityNo: Value(identityNo),
          visitCount: const Value(0),
          totalSpent: const Value(0),
          isBanned: const Value(false),
          notes: Value(notes),
          birthDate: Value(birthDate),
          gender: Value(gender),
          updatedAt: Value(DateTime.now()),
        ));
  }

  Future<void> updateGuest(entities.Guest guest) async {
    await (db.update(db.guests)..where((t) => t.id.equals(guest.id))).write(
      GuestsCompanion(
        name: Value(guest.name),
        language: Value(guest.languageCode),
        email: Value(guest.email),
        phone: Value(guest.phone),
        identityNo: Value(guest.identityNo),
        visitCount: Value(guest.visitCount),
        totalSpent: Value(guest.totalSpent),
        isBanned: Value(guest.isBanned),
        notes: Value(guest.notes),
        birthDate: Value(guest.birthDate),
        gender: Value(guest.gender),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> deleteGuest(String guestId) async {
    await (db.delete(db.guests)..where((t) => t.id.equals(guestId))).go();
  }

  Future<List<entities.RoomType>> fetchRoomTypes() async {
    final types = await db.select(db.roomTypes).get();
    return types
        .map((t) => entities.RoomType(
              id: t.id,
              name: t.name,
              price: t.price,
              description: t.description,
            ))
        .toList();
  }

  Future<void> createRoomType({
    required String hotelId,
    required String name,
    required double price,
    String? description,
  }) async {
    await db.into(db.roomTypes).insert(RoomTypesCompanion.insert(
          id: _uuid(),
          hotelId: hotelId,
          name: name,
          price: Value(price),
          description: Value(description),
        ));
  }

  Future<void> updateRoomType(entities.RoomType type) async {
    await (db.update(db.roomTypes)..where((t) => t.id.equals(type.id))).write(
      RoomTypesCompanion(
        name: Value(type.name),
        price: Value(type.price),
        description: Value(type.description),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> deleteRoomType(String id) async {
    // Check if used
    final used = await (db.select(db.rooms)
          ..where((t) => t.roomTypeId.equals(id)))
        .get();
    if (used.isNotEmpty) {
      throw Exception(
          'Cannot delete room type currently in use by ${used.length} rooms.');
    }
    await (db.delete(db.roomTypes)..where((t) => t.id.equals(id))).go();
  }

  Future<void> createRoom(String name,
      {required String hotelId,
      String? id,
      int capacity = 2,
      entities.RoomStatus status = entities.RoomStatus.clean,
      String? roomTypeId,
      bool isCaravan = false,
      String? licensePlate}) async {
    await db.into(db.rooms).insert(
          RoomsCompanion.insert(
            id: id ?? _uuid(),
            hotelId: hotelId,
            name: name,
            capacity: Value(capacity),
            status: Value(status.name),
            roomTypeId: Value(roomTypeId ?? 'rt_standard'),
            isCaravan: Value(isCaravan),
            licensePlate: Value(licensePlate),
          ),
        );
  }

  Future<void> updateRoom(entities.Room room) async {
    await (db.update(db.rooms)..where((t) => t.id.equals(room.id))).write(
      RoomsCompanion(
        name: Value(room.name),
        capacity: Value(room.capacity),
        status: Value(room.status.name),
        sortOrder: Value(room.sortOrder),
        roomTypeId: Value(room.type?.id),
        updatedAt: Value(DateTime.now()),
        isCaravan: Value(room.isCaravan),
        licensePlate: Value(room.licensePlate),
      ),
    );
  }

  Future<void> deleteRoom(String roomId) async {
    await (db.delete(db.rooms)..where((t) => t.id.equals(roomId))).go();
  }

  // ... (deleteRoom remains same)

  Future<void> updateHotelProfile({
    required String name,
    required String languageCode,
    String? currency,
    String? checkInHour,
    String? checkOutHour,
    double? defaultRoomPrice,
  }) async {
    final hotel = await (db.select(db.hotels)..limit(1)).getSingleOrNull();
    if (hotel != null) {
      await (db.update(db.hotels)..where((t) => t.id.equals(hotel.id))).write(
        HotelsCompanion(
          name: Value(name),
          defaultLanguage: Value(languageCode),
          currency: currency != null ? Value(currency) : const Value.absent(),
          checkInHour:
              checkInHour != null ? Value(checkInHour) : const Value.absent(),
          checkOutHour:
              checkOutHour != null ? Value(checkOutHour) : const Value.absent(),
          defaultRoomPrice: defaultRoomPrice != null
              ? Value(defaultRoomPrice)
              : const Value.absent(),
          updatedAt: Value(DateTime.now()),
        ),
      );
    }
  }

  Future<void> upsertHotelProfile({
    required String id,
    required String name,
    required String languageCode,
    String? currency,
    String? checkInHour,
    String? checkOutHour,
    double? defaultRoomPrice,
    String? logoUrl, // New v10
  }) async {
    await db.into(db.hotels).insertOnConflictUpdate(
          HotelsCompanion.insert(
            id: id,
            name: name,
            defaultLanguage: Value(languageCode),
            currency: Value(currency ?? 'EUR'),
            checkInHour: Value(checkInHour ?? '14:00'),
            checkOutHour: Value(checkOutHour ?? '11:00'),
            defaultRoomPrice: Value(defaultRoomPrice ?? 0.0),
            logoUrl: Value(logoUrl), // New v10
            updatedAt: Value(DateTime.now()),
          ),
        );
  }

  Future<void> updateHotelLogo(String hotelId, String logoUrl) async {
    await (db.update(db.hotels)..where((t) => t.id.equals(hotelId))).write(
      HotelsCompanion(
        logoUrl: Value(logoUrl),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Fetch hotel profile from DB
  Future<Map<String, dynamic>?> getHotel() async {
    final hotel = await (db.select(db.hotels)..limit(1)).getSingleOrNull();
    if (hotel == null) return null;
    return {
      'id': hotel.id,
      'name': hotel.name,
      'currency': hotel.currency,
      'checkInHour': hotel.checkInHour,
      'checkOutHour': hotel.checkOutHour,
      'defaultRoomPrice': hotel.defaultRoomPrice,
      'defaultLanguage': hotel.defaultLanguage,
      'logoUrl': hotel.logoUrl, // New v10
    };
  }

  Future<void> createBooking({
    required String hotelId,
    String? id,
    required String roomId,
    required String guestId,
    required DateTime checkIn,
    required DateTime checkOut,
    double? price,
    String source = 'direct',
    String status = 'reserved',
    String paymentStatus = 'unpaid',
    bool isHourly = false,
    String? notes,
    double? odometerStart,
    double? odometerEnd,
    String? fuelLevel,
    String? fuelLevelReturn,
    double? depositAmount,
    String? deliveryLocation,
    String? returnLocation,
    DateTime? holdUntil,
    DateTime? paymentDueAt,
    bool scheduleNotifications = true,
  }) async {
    final bookingId = id ?? _uuid();
    
    await validateBookingCandidate(
      hotelId: hotelId,
      roomId: roomId,
      guestId: guestId,
      checkIn: checkIn,
      checkOut: checkOut,
      bookingId: bookingId,
      status: status,
    );

    await db.into(db.bookings).insert(BookingsCompanion.insert(
          id: bookingId,
          hotelId: hotelId,
          roomId: roomId,
          guestId: guestId,
          checkIn: checkIn,
          checkOut: checkOut,
          priceTotal: Value(price),
          status: Value(status),
          paymentStatus: Value(paymentStatus),
          source: Value(source),
          isHourly: Value(isHourly),
          notes: Value(notes),
          updatedAt: Value(DateTime.now()),
          odometerStart: Value(odometerStart),
          odometerEnd: Value(odometerEnd),
          fuelLevel: Value(fuelLevel),
          fuelLevelReturn: Value(fuelLevelReturn),
          depositAmount: Value(depositAmount),
          deliveryLocation: Value(deliveryLocation),
          returnLocation: Value(returnLocation),
          holdUntil: Value(status == 'reserved' ? holdUntil : null),
          paymentDueAt: Value(paymentDueAt),
        ));

    await BookingDeletionStore(db).forget(bookingId, hotelId);

    if (scheduleNotifications) await scheduleBookingNotifications(bookingId);
  }

  Future<void> scheduleBookingNotifications(String bookingId) async {
    try {
      final row = await (db.select(db.bookings).join([
        innerJoin(db.rooms, db.rooms.id.equalsExp(db.bookings.roomId)),
        innerJoin(db.guests, db.guests.id.equalsExp(db.bookings.guestId)),
      ])
            ..where(db.bookings.id.equals(bookingId)))
          .getSingle();

      final bookingEntity = _mapBooking(row);
      await notificationServiceProvider
          .scheduleBookingNotifications(
            bookingEntity,
            payments: bookingEntity.paymentDueAt == null ? const [] : await fetchPayments(bookingId),
          );
    } catch (e) {
      debugPrint('Failed to schedule notification: $e');
    }
  }

  Future<void> updateBooking(entities.Booking booking) async {
    final existing = await (db.select(db.bookings)..where((t) => t.id.equals(booking.id))).getSingle();
    final hotelId = existing.hotelId;

    await validateBookingCandidate(
      hotelId: hotelId,
      roomId: booking.room.id,
      guestId: booking.guest.id,
      checkIn: booking.checkIn,
      checkOut: booking.checkOut,
      bookingId: booking.id,
      status: booking.status.name,
    );

    await (db.update(db.bookings)..where((t) => t.id.equals(booking.id))).write(
      BookingsCompanion(
        roomId: Value(booking.room.id),
        guestId: Value(booking.guest.id),
        checkIn: Value(booking.checkIn),
        checkOut: Value(booking.checkOut),
        priceTotal: Value(booking.priceTotal),
        status: Value(booking.status.name),
        paymentStatus: Value(booking.paymentStatus.name),
        source: Value(booking.source),
        isHourly: Value(booking.isHourly),
        notes: Value(booking.notes),
        updatedAt: Value(DateTime.now()),
        odometerStart: Value(booking.odometerStart),
        odometerEnd: Value(booking.odometerEnd),
        fuelLevel: Value(booking.fuelLevel),
        fuelLevelReturn: Value(booking.fuelLevelReturn),
        depositAmount: Value(booking.depositAmount),
        deliveryLocation: Value(booking.deliveryLocation),
        returnLocation: Value(booking.returnLocation),
        holdUntil: Value(booking.status == entities.BookingStatus.reserved ? booking.holdUntil : null),
        paymentDueAt: Value(booking.paymentDueAt),
      ),
    );

    // Recalculate guest stats
    await recalculateGuestStats(booking.guest.id);

    // Update Notification
    await scheduleBookingNotifications(booking.id);
  }

  Future<void> deleteBooking(String bookingId) async {
    await notificationServiceProvider.cancelNotificationsForBooking(bookingId);
    await BookingDeletionStore(db).deleteLocally(bookingId);
  }

  // Payment Methods
  Future<List<entities.Payment>> fetchPayments(String bookingId) async {
    final payments = await (db.select(db.payments)
          ..where((t) => t.bookingId.equals(bookingId))
          ..orderBy([
            (t) => OrderingTerm(expression: t.date, mode: OrderingMode.desc)
          ]))
        .get();

    return payments
        .map((p) => entities.Payment(
              id: p.id,
              bookingId: p.bookingId,
              amount: p.amount,
              date: p.date,
              method: p.method,
              type: p.type,
              notes: p.notes,
            ))
        .toList();
  }

  Future<void> createPayment({
    required String bookingId,
    required double amount,
    required DateTime date,
    required String method,
    required String type,
    String? notes,
  }) async {
    await db.into(db.payments).insert(PaymentsCompanion.insert(
          id: _uuid(),
          bookingId: bookingId,
          amount: amount,
          date: date,
          method: Value(method),
          type: Value(type),
          notes: Value(notes),
        ));

    // Recalculate guest stats
    final booking = await (db.select(db.bookings)
          ..where((t) => t.id.equals(bookingId)))
        .getSingle();
    await recalculateGuestStats(booking.guestId);
    if (booking.paymentDueAt != null) await scheduleBookingNotifications(booking.id);
  }

  Future<void> updatePayment(entities.Payment payment) async {
    await (db.update(db.payments)..where((t) => t.id.equals(payment.id))).write(
      PaymentsCompanion(
        amount: Value(payment.amount),
        date: Value(payment.date),
        method: Value(payment.method),
        type: Value(payment.type),
        notes: Value(payment.notes),
      ),
    );

    // Recalculate guest stats
    final p = await (db.select(db.payments)
          ..where((t) => t.id.equals(payment.id)))
        .getSingle();
    final booking = await (db.select(db.bookings)
          ..where((t) => t.id.equals(p.bookingId)))
        .getSingle();
    await recalculateGuestStats(booking.guestId);
    if (booking.paymentDueAt != null) await scheduleBookingNotifications(booking.id);
  }

  Future<void> deletePayment(String paymentId) async {
    final p = await (db.select(db.payments)
          ..where((t) => t.id.equals(paymentId)))
        .getSingle();
    final booking = await (db.select(db.bookings)
          ..where((t) => t.id.equals(p.bookingId)))
        .getSingle();

    await (db.delete(db.payments)..where((t) => t.id.equals(paymentId))).go();

    await recalculateGuestStats(booking.guestId);
    if (booking.paymentDueAt != null) await scheduleBookingNotifications(booking.id);
  }

  // Expense Methods
  Future<List<entities.Expense>> fetchExpenses({String? hotelId}) async {
    final entries = await fetchFinanceTransactions(hotelId: hotelId);
    return entries.where((entry) => !entry.isIncome).toList();
  }

  Future<List<entities.Expense>> fetchManualIncome({String? hotelId}) async {
    final entries = await fetchFinanceTransactions(hotelId: hotelId);
    return entries.where((entry) => entry.isIncome).toList();
  }

  Future<List<entities.Expense>> fetchFinanceTransactions({
    String? hotelId,
  }) async {
    final resolvedHotelId = await _resolveHotelId(hotelId);
    if (resolvedHotelId.isEmpty) return const [];

    final entries = await (db.select(db.expenses)
          ..where((t) => t.hotelId.equals(resolvedHotelId))
          ..orderBy([
            (t) => OrderingTerm(expression: t.date, mode: OrderingMode.desc)
          ]))
        .get();

    return entries
        .map((e) => entities.Expense(
              id: e.id,
              description: e.description,
              amount: e.amount,
              date: e.date,
              category: e.category,
            ))
        .toList();
  }

  Future<void> createIncome({
    required String description,
    required double amount,
    required DateTime date,
    required String category,
    String? hotelId,
  }) {
    final normalizedCategory = category.trim().toLowerCase();
    return createExpense(
      hotelId: hotelId,
      description: description,
      amount: amount,
      date: date,
      category: normalizedCategory.startsWith(_incomeCategoryPrefix)
          ? normalizedCategory
          : '$_incomeCategoryPrefix$normalizedCategory',
    );
  }

  Future<void> createExpense({
    required String description,
    required double amount,
    required DateTime date,
    required String category,
    String? hotelId,
  }) async {
    final resolvedHotelId = await _resolveHotelId(hotelId);
    if (resolvedHotelId.isEmpty) {
      throw Exception('Hotel not found for expense insert');
    }

    await db.into(db.expenses).insert(
          ExpensesCompanion.insert(
            id: _uuid(),
            hotelId: resolvedHotelId,
            description: description,
            amount: amount,
            date: date,
            category: Value(category),
          ),
        );
  }

  Future<void> deleteExpense(String expenseId) async {
    await (db.delete(db.expenses)..where((t) => t.id.equals(expenseId))).go();
  }

  Future<void> renameExpenseCategory(String oldCategory, String newCategory) async {
    await (db.update(db.expenses)
          ..where((t) => t.category.equals(oldCategory)))
        .write(ExpensesCompanion(category: Value(newCategory)));
  }

  Future<void> deleteExpenseCategory(String categoryCode) async {
    await (db.update(db.expenses)
          ..where((t) => t.category.equals(categoryCode)))
        .write(const ExpensesCompanion(category: Value('other')));
  }

  Future<String> _resolveHotelId(String? hotelId) async {
    if (hotelId != null && hotelId.isNotEmpty) return hotelId;

    final user = await db.select(db.users).getSingleOrNull();
    if (user?.hotelId != null && user!.hotelId!.isNotEmpty) {
      return user.hotelId!;
    }

    final hotel = await db.select(db.hotels).getSingleOrNull();
    return hotel?.id ?? '';
  }

  /// Salted SHA-256 password hash stored as `sha256$<salt>$<hex>`.
  static String hashPassword(String password, {String? salt}) {
    final resolvedSalt = salt ?? _passwordSalt();
    final digest = sha256.convert(utf8.encode('$resolvedSalt:$password'));
    return '$_passwordHashPrefix$resolvedSalt\$$digest';
  }

  /// Verifies [password] against a value produced by [hashPassword].
  static bool verifyPasswordHash(String password, String stored) {
    if (!stored.startsWith(_passwordHashPrefix)) return false;
    final parts = stored.split(r'$');
    if (parts.length != 3 || parts[1].isEmpty) return false;
    final expected = hashPassword(password, salt: parts[1]);
    if (expected.length != stored.length) return false;
    var diff = 0;
    for (var i = 0; i < expected.length; i++) {
      diff |= expected.codeUnitAt(i) ^ stored.codeUnitAt(i);
    }
    return diff == 0;
  }

  static const _passwordHashPrefix = r'sha256$';
  // Placeholder values that never represent a real local password.
  static const _nonPasswordMarkers = {'', 'social_login'};

  static String _passwordSalt() {
    final rng = Random.secure();
    return base64Url
        .encode(List<int>.generate(16, (_) => rng.nextInt(256)))
        .replaceAll('=', '');
  }

  // Auth Methods
  Future<entities.UserProfile?> loginUser(String email, String password) async {
    final candidates = await (db.select(db.users)
          ..where((u) => u.email.equals(email)))
        .get();

    User? matched;
    for (final candidate in candidates) {
      final stored = candidate.passwordHash;
      if (stored.startsWith(_passwordHashPrefix)) {
        if (verifyPasswordHash(password, stored)) matched = candidate;
      } else if (!_nonPasswordMarkers.contains(stored) && stored == password) {
        // Legacy plain-text row: accept once and upgrade it to a salted hash.
        await (db.update(db.users)..where((u) => u.id.equals(candidate.id)))
            .write(UsersCompanion(passwordHash: Value(hashPassword(password))));
        matched = candidate;
      }
      if (matched != null) break;
    }

    if (matched == null) return null;
    final user = matched;

    final hotel = await (db.select(db.hotels)
          ..where((h) => h.id.equals(user.hotelId ?? '')))
        .getSingleOrNull();

    return entities.UserProfile(
      hotelId: user.hotelId ?? '',
      email: user.email,
      displayName: user.email.split('@').first,
      hotelName: hotel?.name ?? 'Unknown Hotel',
      languageCode: hotel?.defaultLanguage ?? 'en',
      plan: _mapPlan(user.plan),
      currency: hotel?.currency ?? 'EUR',
      checkInHour: hotel?.checkInHour ?? '14:00',
      checkOutHour: hotel?.checkOutHour ?? '11:00',
      defaultRoomPrice: hotel?.defaultRoomPrice ?? 0.0,
      logoUrl: hotel?.logoUrl, // New v10
    );
  }

  Future<entities.UserProfile?> restoreOrCreateSocialUser({
    required String? email,
    required String languageCode,
  }) async {
    final hotel = await db.select(db.hotels).getSingleOrNull();
    if (hotel == null) return null;

    final resolvedEmail = (email != null && email.trim().isNotEmpty)
        ? email.trim()
        : 'social_${hotel.id}@boutiflow.local';

    var user = await (db.select(db.users)
          ..where((u) =>
              u.email.equals(resolvedEmail) | u.hotelId.equals(hotel.id)))
        .getSingleOrNull();

    if (user == null) {
      await db.into(db.users).insert(
            UsersCompanion.insert(
              id: _uuid(),
              email: resolvedEmail,
              passwordHash: 'social_login',
              hotelId: Value(hotel.id),
              role: const Value('owner'),
              plan: const Value('free'),
            ),
          );
      user = await (db.select(db.users)
            ..where((u) => u.email.equals(resolvedEmail)))
          .getSingle();
    }

    return entities.UserProfile(
      hotelId: hotel.id,
      email: user.email,
      displayName: user.email.split('@').first,
      hotelName: hotel.name,
      languageCode: hotel.defaultLanguage.isNotEmpty
          ? hotel.defaultLanguage
          : languageCode,
      plan: _mapPlan(user.plan),
      currency: hotel.currency,
      checkInHour: hotel.checkInHour,
      checkOutHour: hotel.checkOutHour,
      defaultRoomPrice: hotel.defaultRoomPrice,
      logoUrl: hotel.logoUrl, // New v10
    );
  }

  /// Get existing logged in user (for session restoration)
  Future<entities.UserProfile?> getLoggedInUser() async {
    // Get the first user in the database (single-user app)
    final user = await db.select(db.users).getSingleOrNull();

    if (user == null) return null;

    final hotel = await (db.select(db.hotels)
          ..where((h) => h.id.equals(user.hotelId ?? '')))
        .getSingleOrNull();

    if (hotel == null) return null;

    return entities.UserProfile(
      hotelId: user.hotelId ?? '',
      email: user.email,
      displayName: user.email.split('@').first,
      hotelName: hotel.name,
      languageCode: hotel.defaultLanguage,
      plan: _mapPlan(user.plan),
      currency: hotel.currency,
      checkInHour: hotel.checkInHour,
      checkOutHour: hotel.checkOutHour,
      defaultRoomPrice: hotel.defaultRoomPrice,
      logoUrl: hotel.logoUrl, // New v10
    );
  }

  Future<void> registerUser({
    required String email,
    required String password,
    required String hotelName,
    required String languageCode,
    String? currency,
  }) async {
    final hotelId = _uuid();

    // Create Hotel
    await db.into(db.hotels).insert(HotelsCompanion.insert(
          id: hotelId,
          name: hotelName,
          defaultLanguage: Value(languageCode),
          currency: currency != null ? Value(currency) : const Value.absent(),
        ));

    // Create User
    await db.into(db.users).insert(UsersCompanion.insert(
          id: _uuid(),
          email: email,
          passwordHash: hashPassword(password),
          hotelId: Value(hotelId),
          role: const Value('owner'),
          plan: const Value('free'),
        ));

    // NOTE: Do not create default rooms here - let onboarding handle it
  }

  /// Persist current user's plan in local database.
  Future<void> updateCurrentUserPlan(String plan) async {
    final user = await db.select(db.users).getSingleOrNull();
    if (user == null) return;

    await (db.update(db.users)..where((t) => t.id.equals(user.id))).write(
      UsersCompanion(
        plan: Value(plan),
      ),
    );
  }

  entities.PlanType _mapPlan(String plan) {
    return entities.PlanType.values.firstWhere(
      (e) => e.name == plan,
      orElse: () => entities.PlanType.free,
    );
  }

  Future<void> recalculateGuestStats(String guestId) async {
    // Calculate total spent from payments
    final payments = await (db.select(db.payments).join([
      innerJoin(db.bookings, db.bookings.id.equalsExp(db.payments.bookingId)),
    ])
          ..where(db.bookings.guestId.equals(guestId)))
        .get();

    double totalSpent = 0;
    for (final row in payments) {
      final payment = row.readTable(db.payments);
      if (payment.type == 'payment') {
        totalSpent += payment.amount;
      } else if (payment.type == 'refund') {
        totalSpent -= payment.amount;
      }
    }

    // Calculate visit count (completed bookings)
    final bookings = await (db.select(db.bookings)
          ..where(
              (t) => t.guestId.equals(guestId) & t.status.equals('checkedOut')))
        .get();

    final visitCount = bookings.length;

    // Update guest
    await (db.update(db.guests)..where((t) => t.id.equals(guestId))).write(
      GuestsCompanion(
        totalSpent: Value(totalSpent),
        visitCount: Value(visitCount),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  // Guest Documents
  Future<void> createGuestDocument({
    required String guestId,
    required String filePath,
    String? description,
  }) async {
    await db.into(db.guestDocuments).insert(GuestDocumentsCompanion.insert(
          id: _uuid(),
          guestId: guestId,
          filePath: filePath,
          description: Value(description),
        ));
  }

  Future<List<entities.GuestDocument>> fetchGuestDocuments(
      String guestId) async {
    final docs = await (db.select(db.guestDocuments)
          ..where((t) => t.guestId.equals(guestId))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc)
          ]))
        .get();

    return docs
        .map((d) => entities.GuestDocument(
              id: d.id,
              guestId: d.guestId,
              filePath: d.filePath,
              description: d.description,
              createdAt: d.createdAt,
            ))
        .toList();
  }

  Future<void> deleteGuestDocument(String id) async {
    await (db.delete(db.guestDocuments)..where((t) => t.id.equals(id))).go();
  }

  Future<void> createBookingChannel({required String hotelId, required String name}) async {
    // Stub
  }

  Future<void> deleteBookingChannel(String id) async {
    // Stub
  }

  Future<List<entities.RoomServiceOrder>> fetchRoomServiceOrders(String hotelId) async {
    final query = db.select(db.roomServiceOrders)
      ..where((t) => t.hotelId.equals(hotelId))
      ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]);
    
    final rows = await query.get();
    
    return rows.map((row) {
      return entities.RoomServiceOrder(
        id: row.id,
        hotelId: row.hotelId,
        roomId: row.roomId,
        itemName: row.itemName,
        quantity: row.quantity,
        price: row.price,
        notes: row.notes,
        status: entities.RoomServiceStatus.values.firstWhere(
          (e) => e.name == row.status,
          orElse: () => entities.RoomServiceStatus.pending,
        ),
        createdAt: row.createdAt,
      );
    }).toList();
  }

  Future<void> updateRoomServiceStatus(String orderId, String newStatus) async {
    await (db.update(db.roomServiceOrders)..where((t) => t.id.equals(orderId))).write(
      RoomServiceOrdersCompanion(
        status: Value(newStatus),
      ),
    );
    await _syncRoomServiceFinance(orderId);
  }

  Future<void> updateRoomServiceOrder({
    required String orderId,
    required String roomId,
    required String itemName,
    required int quantity,
    required double price,
    String? notes,
  }) async {
    await (db.update(db.roomServiceOrders)..where((t) => t.id.equals(orderId))).write(
      RoomServiceOrdersCompanion(
        roomId: Value(roomId),
        itemName: Value(itemName),
        quantity: Value(quantity),
        price: Value(price),
        notes: Value(notes),
      ),
    );
    await _syncRoomServiceFinance(orderId);
  }

  Future<void> deleteRoomServiceOrder(String orderId) async {
    await (db.delete(db.roomServiceOrders)..where((t) => t.id.equals(orderId))).go();
    await _syncRoomServiceFinance(orderId);
  }

  Future<void> createRoomServiceOrder({
    required String hotelId,
    required String roomId,
    required String itemName,
    required int quantity,
    required double price,
    String? notes,
  }) async {
    final id = _uuid();
    await db.into(db.roomServiceOrders).insert(
      RoomServiceOrdersCompanion.insert(
        id: id,
        hotelId: hotelId,
        roomId: roomId,
        itemName: itemName,
        quantity: Value(quantity),
        price: price,
        notes: Value(notes),
        status: const Value('pending'),
        createdAt: Value(DateTime.now()),
      ),
    );
  }

  String _uuid() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    bytes[6] = (bytes[6] & 0x0F) | 0x40;
    bytes[8] = (bytes[8] & 0x3F) | 0x80;
    String hex(int n) => n.toRadixString(16).padLeft(2, '0');
    return '${hex(bytes[0])}${hex(bytes[1])}${hex(bytes[2])}${hex(bytes[3])}-'
        '${hex(bytes[4])}${hex(bytes[5])}-'
        '${hex(bytes[6])}${hex(bytes[7])}-'
        '${hex(bytes[8])}${hex(bytes[9])}-'
        '${hex(bytes[10])}${hex(bytes[11])}${hex(bytes[12])}${hex(bytes[13])}${hex(bytes[14])}${hex(bytes[15])}';
  }

  Future<void> _syncRoomServiceFinance(String orderId) async {
    final orderRaw = await (db.select(db.roomServiceOrders)
          ..where((t) => t.id.equals(orderId)))
        .getSingleOrNull();

    if (orderRaw == null) {
      await (db.delete(db.expenses)..where((t) => t.id.equals('rs_$orderId'))).go();
      return;
    }

    if (orderRaw.status == 'delivered') {
      final room = await (db.select(db.rooms)
            ..where((t) => t.id.equals(orderRaw.roomId)))
          .getSingleOrNull();
      final roomName = room?.name ?? '?';

      await db.into(db.expenses).insert(
            ExpensesCompanion.insert(
              id: 'rs_$orderId',
              hotelId: orderRaw.hotelId,
              description: 'Room Service: ${orderRaw.itemName} ($roomName)',
              amount: orderRaw.price * orderRaw.quantity,
              date: orderRaw.createdAt,
              category: const Value('income:service'),
            ),
            mode: InsertMode.insertOrReplace,
          );
    } else {
      await (db.delete(db.expenses)..where((t) => t.id.equals('rs_$orderId'))).go();
    }
  }

  Future<entities.Guest> fetchGuest(String guestId) async {
    final guest = await (db.select(db.guests)..where((t) => t.id.equals(guestId))).getSingle();
    return entities.Guest(
      id: guest.id,
      name: guest.name,
      languageCode: guest.language ?? 'en',
      email: guest.email,
      phone: guest.phone,
      isBanned: guest.isBanned,
      notes: guest.notes,
      visitCount: guest.visitCount,
      totalSpent: guest.totalSpent,
      identityNo: guest.identityNo,
    );
  }

  Future<void> validateBookingCandidate({
    required String hotelId,
    required String roomId,
    required String guestId,
    required DateTime checkIn,
    required DateTime checkOut,
    String? bookingId,
    String? status,
  }) async {
    if (checkOut.isBefore(checkIn) || checkOut.isAtSameMomentAs(checkIn)) {
      throw BookingValidationException(
        BookingValidationErrorType.invalidDateRange,
        'Check-out must be after check-in',
      );
    }

    final bookings = await fetchBookings(hotelId);
    entities.Guest? candidateGuest;
    try {
      candidateGuest = await fetchGuest(guestId);
    } catch (_) {}

    for (final b in bookings) {
      if (b.id == bookingId) continue;
      if (b.status == entities.BookingStatus.cancelled || status == 'cancelled') continue;

      final overlaps = checkIn.isBefore(b.checkOut) && b.checkIn.isBefore(checkOut);
      if (!overlaps) continue;

      if (b.room.id == roomId) {
        throw BookingValidationException(
          BookingValidationErrorType.roomConflict,
          'Room Conflict',
          b,
        );
      }

      if (candidateGuest != null) {
        final existingGuest = b.guest;
        final sameId = existingGuest.id == candidateGuest.id;
        final samePhone = candidateGuest.phone != null &&
            candidateGuest.phone!.isNotEmpty &&
            candidateGuest.phone == existingGuest.phone;
        final sameIdentity = candidateGuest.identityNo != null &&
            candidateGuest.identityNo!.isNotEmpty &&
            candidateGuest.identityNo == existingGuest.identityNo;

        if (sameId || samePhone || sameIdentity) {
          throw BookingValidationException(
            BookingValidationErrorType.guestConflict,
            'Guest Conflict',
            b,
          );
        }
      }
    }
  }

  Future<void> wipeAllData(String hotelId) async {
    await db.transaction(() async {
      await db.delete(db.payments).go();
      await db.delete(db.guestDocuments).go();
      await db.delete(db.messagesLog).go();
      await db.delete(db.bookings).go();
      await db.delete(db.roomServiceOrders).go();
      await db.delete(db.rooms).go();
      await db.delete(db.guests).go();
      await db.delete(db.roomTypes).go();
      await db.delete(db.expenses).go();
      await db.delete(db.messageTemplates).go();

      await db.seedDefaultData(hotelId);
    });
  }
}

enum BookingValidationErrorType {
  roomConflict,
  guestConflict,
  invalidDateRange,
}

class BookingValidationException implements Exception {
  final BookingValidationErrorType type;
  final entities.Booking? conflictingBooking;
  final String message;

  BookingValidationException(this.type, [this.message = '', this.conflictingBooking]);

  @override
  String toString() => message;
}

const String unassignedRoomTypeReportKey = 'Unassigned';
