import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'boutiflow_service.dart';
import 'booking_deletion_store.dart';
import '../core/models/entities.dart' show PlanType;
import '../core/services/plan_limits.dart';
import '../data/database.dart';

class BackupService {
  final BoutiFlowService _service;

  BackupService(this._service);

  Future<void> exportData(String hotelId) async {
    final guests = await _service.fetchGuests(hotelId);
    final rooms = await _service.fetchRooms(hotelId);
    final bookings = await _service.fetchBookings(hotelId);

    final roomTypes = await (_service.db.select(_service.db.roomTypes)..where((t) => t.hotelId.equals(hotelId))).get();

    final paymentsQuery = _service.db.select(_service.db.payments).join([
      innerJoin(_service.db.bookings, _service.db.bookings.id.equalsExp(_service.db.payments.bookingId))
    ])..where(_service.db.bookings.hotelId.equals(hotelId));
    final paymentsRows = await paymentsQuery.get();

    final expenses = await (_service.db.select(_service.db.expenses)..where((t) => t.hotelId.equals(hotelId))).get();

    final orders = await (_service.db.select(_service.db.roomServiceOrders)..where((t) => t.hotelId.equals(hotelId))).get();

    final templates = await (_service.db.select(_service.db.messageTemplates)..where((t) => t.hotelId.equals(hotelId))).get();

    final logs = await (_service.db.select(_service.db.messagesLog)..where((t) => t.hotelId.equals(hotelId))).get();

    final docsQuery = _service.db.select(_service.db.guestDocuments).join([
      innerJoin(_service.db.guests, _service.db.guests.id.equalsExp(_service.db.guestDocuments.guestId))
    ])..where(_service.db.guests.hotelId.equals(hotelId));
    final docsRows = await docsQuery.get();

    final data = {
      'version': 1,
      'timestamp': DateTime.now().toIso8601String(),
      'guests': guests.map((g) => {
        'id': g.id,
        'name': g.name,
        'email': g.email,
        'phone': g.phone,
        'language': g.languageCode,
        'visitCount': g.visitCount,
        'totalSpent': g.totalSpent,
        'isBanned': g.isBanned,
        'notes': g.notes,
        'identityNo': g.identityNo,
        'birthDate': g.birthDate?.toIso8601String(),
        'gender': g.gender,
      }).toList(),
      'rooms': rooms.map((r) => {
        'id': r.id,
        'name': r.name,
        'capacity': r.capacity,
        'status': r.status.name,
        'sortOrder': r.sortOrder,
        'roomTypeId': r.type?.id,
        'isCaravan': r.isCaravan,
        'licensePlate': r.licensePlate,
      }).toList(),
      'bookings': bookings.map((b) => {
        'id': b.id,
        'roomId': b.room.id,
        'guestId': b.guest.id,
        'checkIn': b.checkIn.toIso8601String(),
        'checkOut': b.checkOut.toIso8601String(),
        'status': b.status.name,
        'paymentStatus': b.paymentStatus.name,
        'price': b.priceTotal,
        'source': b.source,
        'isHourly': b.isHourly,
        'notes': b.notes,
        'holdUntil': b.holdUntil?.toUtc().toIso8601String(),
        'paymentDueAt': b.paymentDueAt?.toUtc().toIso8601String(),
        'odometerStart': b.odometerStart,
        'odometerEnd': b.odometerEnd,
        'fuelLevel': b.fuelLevel,
        'fuelLevelReturn': b.fuelLevelReturn,
        'depositAmount': b.depositAmount,
        'deliveryLocation': b.deliveryLocation,
        'returnLocation': b.returnLocation,
      }).toList(),
      'roomTypes': roomTypes.map((t) => {
        'id': t.id,
        'name': t.name,
        'price': t.price,
        'description': t.description,
      }).toList(),
      'payments': paymentsRows.map((row) {
        final p = row.readTable(_service.db.payments);
        return {
          'id': p.id,
          'bookingId': p.bookingId,
          'amount': p.amount,
          'date': p.date.toIso8601String(),
          'method': p.method,
          'type': p.type,
          'notes': p.notes,
        };
      }).toList(),
      'expenses': expenses.map((e) => {
        'id': e.id,
        'description': e.description,
        'amount': e.amount,
        'date': e.date.toIso8601String(),
        'category': e.category,
      }).toList(),
      'roomServiceOrders': orders.map((o) => {
        'id': o.id,
        'roomId': o.roomId,
        'itemName': o.itemName,
        'quantity': o.quantity,
        'price': o.price,
        'notes': o.notes,
        'status': o.status,
        'createdAt': o.createdAt.toIso8601String(),
      }).toList(),
      'messageTemplates': templates.map((t) => {
        'id': t.id,
        'code': t.code,
        'language': t.language,
        'title': t.title,
        'body': t.body,
        'isCustom': t.isCustom,
      }).toList(),
      'messagesLog': logs.map((l) => {
        'id': l.id,
        'guestId': l.guestId,
        'templateCode': l.templateCode,
        'language': l.language,
        'renderedBody': l.renderedBody,
        'channel': l.channel,
        'createdAt': l.createdAt.toIso8601String(),
      }).toList(),
      'guestDocuments': docsRows.map((row) {
        final d = row.readTable(_service.db.guestDocuments);
        return {
          'id': d.id,
          'guestId': d.guestId,
          'filePath': d.filePath,
          'description': d.description,
          'createdAt': d.createdAt.toIso8601String(),
        };
      }).toList(),
    };

    final jsonString = jsonEncode(data);
    final dateStr = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final fileName = 'boutiflow_backup_$dateStr.json';

    final directory = await getApplicationDocumentsDirectory();
    final file = File('${directory.path}/$fileName');
    await file.writeAsString(jsonString);

    await Share.shareXFiles([XFile(file.path)], text: 'BoutiFlow Backup');
  }

  static const int supportedBackupVersion = 1;

  /// Lets the user pick a backup file and imports it.
  ///
  /// Never throws for expected situations: a cancelled picker, an invalid or
  /// unsupported file, or a backup exceeding the Free plan limits are reported
  /// through [BackupImportResult.status] so the UI can show a proper message.
  ///
  /// [pickFileContent] is injectable for tests; it returns null on cancel.
  Future<BackupImportResult> importData(
    String hotelId, {
    required PlanType plan,
    Future<String?> Function()? pickFileContent,
  }) async {
    final String? content;
    try {
      content = await (pickFileContent ?? _pickBackupFileContent)();
    } catch (e) {
      debugPrint('Backup file read error: $e');
      return const BackupImportResult(BackupImportStatus.failed);
    }
    if (content == null) {
      return const BackupImportResult(BackupImportStatus.cancelled);
    }
    return importFromJson(hotelId, content, plan: plan);
  }

  Future<String?> _pickBackupFileContent() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (result == null || result.files.isEmpty) return null;
    final picked = result.files.single;
    if (picked.path != null) {
      return File(picked.path!).readAsString();
    }
    if (picked.bytes != null) {
      return utf8.decode(picked.bytes!);
    }
    return null;
  }

  /// Validates and imports a backup JSON document.
  ///
  /// Free users cannot import a backup that would take them over the Free plan
  /// room/booking limits; the import is refused as a whole (nothing written).
  Future<BackupImportResult> importFromJson(
    String hotelId,
    String content, {
    required PlanType plan,
  }) async {
    final Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(content);
      if (decoded is! Map<String, dynamic>) {
        return const BackupImportResult(BackupImportStatus.invalidFile);
      }
      data = decoded;
    } on FormatException {
      return const BackupImportResult(BackupImportStatus.invalidFile);
    }

    final version = data['version'];
    if (version is! int) {
      return const BackupImportResult(BackupImportStatus.invalidFile);
    }
    if (version != supportedBackupVersion) {
      return const BackupImportResult(BackupImportStatus.unsupportedVersion);
    }
    for (final key in const [
      'roomTypes',
      'rooms',
      'guests',
      'bookings',
      'payments',
      'expenses',
      'roomServiceOrders',
      'messageTemplates',
      'messagesLog',
      'guestDocuments',
    ]) {
      final value = data[key];
      if (value != null && value is! List) {
        return const BackupImportResult(BackupImportStatus.invalidFile);
      }
    }

    try {
      final db = _service.db;
      final existingRooms = await (db.select(db.rooms)
            ..where((t) => t.hotelId.equals(hotelId)))
          .get();
      final existingBookings = await (db.select(db.bookings)
            ..where((t) => t.hotelId.equals(hotelId)))
          .get();
      final roomsAfter = _mergedCount(
        existingRooms.map((r) => r.id),
        data['rooms'] as List?,
      );
      final bookingsAfter = _mergedCount(
        existingBookings.map((b) => b.id),
        data['bookings'] as List?,
      );

      if (!PlanLimits.isPremium(plan) &&
          (roomsAfter > PlanLimits.freeMaxRooms ||
              bookingsAfter > PlanLimits.freeMaxBookingsTotal)) {
        return BackupImportResult(
          BackupImportStatus.exceedsFreePlan,
          roomCount: roomsAfter,
          bookingCount: bookingsAfter,
        );
      }

      await _importParsed(hotelId, data);
      return BackupImportResult(
        BackupImportStatus.imported,
        roomCount: roomsAfter,
        bookingCount: bookingsAfter,
      );
    } catch (e) {
      debugPrint('Backup import error: $e');
      return const BackupImportResult(BackupImportStatus.failed);
    }
  }

  /// Merges existing ids with the backup's ids (imports use insert-or-replace
  /// by id) and returns how many distinct rows there would be.
  static int _mergedCount(Iterable<String> existingIds, List? backupRows) {
    final ids = existingIds.toSet();
    for (final row in backupRows ?? const []) {
      if (row is Map && row['id'] != null) ids.add(row['id'].toString());
    }
    return ids.length;
  }

  Future<void> _importParsed(String hotelId, Map<String, dynamic> data) async {
    {
      // Import logic
      // 1. Room Types
      if (data['roomTypes'] != null) {
        final roomTypes = (data['roomTypes'] as List).cast<Map<String, dynamic>>();
        for (var t in roomTypes) {
          try {
            await _service.db.into(_service.db.roomTypes).insert(
              RoomTypesCompanion.insert(
                id: t['id'],
                hotelId: hotelId,
                name: t['name'],
                price: Value((t['price'] as num?)?.toDouble() ?? 0.0),
                description: Value(t['description']),
              ),
              mode: InsertMode.insertOrReplace,
            );
          } catch (e) {
            debugPrint('Error importing room type ${t['id']}: $e');
          }
        }
      }

      // 2. Rooms
      if (data['rooms'] != null) {
        final rooms = (data['rooms'] as List).cast<Map<String, dynamic>>();
        for (var r in rooms) {
          try {
            await _service.db.into(_service.db.rooms).insert(
              RoomsCompanion.insert(
                id: r['id'],
                hotelId: hotelId,
                name: r['name'],
                capacity: Value(r['capacity'] ?? 2),
                status: Value(r['status'] ?? 'clean'),
                sortOrder: Value(r['sortOrder'] ?? 0),
                roomTypeId: Value(r['roomTypeId']),
                isCaravan: Value(r['isCaravan'] ?? false),
                licensePlate: Value(r['licensePlate']),
              ),
              mode: InsertMode.insertOrReplace,
            );
          } catch (e) {
            debugPrint('Error importing room ${r['id']}: $e');
          }
        }
      }

      // 3. Guests
      if (data['guests'] != null) {
        final guests = (data['guests'] as List).cast<Map<String, dynamic>>();
        for (var g in guests) {
          try {
            await _service.db.into(_service.db.guests).insert(
              GuestsCompanion.insert(
                id: g['id'],
                hotelId: hotelId,
                name: g['name'],
                phone: Value(g['phone']),
                email: Value(g['email']),
                language: Value(g['language']),
                visitCount: Value(g['visitCount'] ?? 0),
                totalSpent: Value((g['totalSpent'] as num?)?.toDouble() ?? 0.0),
                isBanned: Value(g['isBanned'] ?? false),
                notes: Value(g['notes']),
                identityNo: Value(g['identityNo']),
                birthDate: Value(g['birthDate'] != null ? DateTime.tryParse(g['birthDate']) : null),
                gender: Value(g['gender']),
              ),
              mode: InsertMode.insertOrReplace,
            );
          } catch (e) {
            debugPrint('Error importing guest ${g['id']}: $e');
          }
        }
      }

      // 4. Bookings
      if (data['bookings'] != null) {
        final bookings = (data['bookings'] as List).cast<Map<String, dynamic>>();
        for (var b in bookings) {
          try {
            await _service.db.into(_service.db.bookings).insert(
              BookingsCompanion.insert(
                id: b['id'],
                hotelId: hotelId,
                roomId: b['roomId'],
                guestId: b['guestId'],
                checkIn: DateTime.parse(b['checkIn']),
                checkOut: DateTime.parse(b['checkOut']),
                status: Value(b['status'] ?? 'reserved'),
                source: Value(b['source'] ?? 'direct'),
                priceTotal: Value((b['price'] as num?)?.toDouble()),
                paymentStatus: Value(b['paymentStatus'] ?? 'unpaid'),
                notes: Value(b['notes']),
                isHourly: Value(b['isHourly'] ?? false),
                holdUntil: Value(DateTime.tryParse(b['holdUntil'] as String? ?? '')?.toLocal()),
                paymentDueAt: Value(DateTime.tryParse(b['paymentDueAt'] as String? ?? '')?.toLocal()),
                odometerStart: Value((b['odometerStart'] as num?)?.toDouble()),
                odometerEnd: Value((b['odometerEnd'] as num?)?.toDouble()),
                fuelLevel: Value(b['fuelLevel']),
                fuelLevelReturn: Value(b['fuelLevelReturn']),
                depositAmount: Value((b['depositAmount'] as num?)?.toDouble()),
                deliveryLocation: Value(b['deliveryLocation']),
                returnLocation: Value(b['returnLocation']),
              ),
              mode: InsertMode.insertOrReplace,
            );
            await BookingDeletionStore(_service.db).forget(b['id'], hotelId);
          } catch (e) {
            debugPrint('Error importing booking ${b['id']}: $e');
          }
        }
      }

      // 5. Payments
      if (data['payments'] != null) {
        final payments = (data['payments'] as List).cast<Map<String, dynamic>>();
        for (var p in payments) {
          try {
            await _service.db.into(_service.db.payments).insert(
              PaymentsCompanion.insert(
                id: p['id'],
                bookingId: p['bookingId'],
                amount: (p['amount'] as num).toDouble(),
                date: DateTime.parse(p['date']),
                method: Value(p['method'] ?? 'cash'),
                type: Value(p['type'] ?? 'payment'),
                notes: Value(p['notes']),
              ),
              mode: InsertMode.insertOrReplace,
            );
          } catch (e) {
            debugPrint('Error importing payment ${p['id']}: $e');
          }
        }
      }

      // 6. Expenses
      if (data['expenses'] != null) {
        final expenses = (data['expenses'] as List).cast<Map<String, dynamic>>();
        for (var e in expenses) {
          try {
            await _service.db.into(_service.db.expenses).insert(
              ExpensesCompanion.insert(
                id: e['id'],
                hotelId: hotelId,
                description: e['description'],
                amount: (e['amount'] as num).toDouble(),
                date: DateTime.parse(e['date']),
                category: Value(e['category'] ?? 'Other'),
              ),
              mode: InsertMode.insertOrReplace,
            );
          } catch (err) {
            debugPrint('Error importing expense ${e['id']}: $err');
          }
        }
      }

      // 7. Room Service Orders
      if (data['roomServiceOrders'] != null) {
        final orders = (data['roomServiceOrders'] as List).cast<Map<String, dynamic>>();
        for (var o in orders) {
          try {
            await _service.db.into(_service.db.roomServiceOrders).insert(
              RoomServiceOrdersCompanion.insert(
                id: o['id'],
                hotelId: hotelId,
                roomId: o['roomId'],
                itemName: o['itemName'],
                quantity: Value(o['quantity'] ?? 1),
                price: (o['price'] as num).toDouble(),
                notes: Value(o['notes']),
                status: Value(o['status'] ?? 'pending'),
                createdAt: Value(DateTime.parse(o['createdAt'])),
              ),
              mode: InsertMode.insertOrReplace,
            );
          } catch (e) {
            debugPrint('Error importing room service order ${o['id']}: $e');
          }
        }
      }

      // 8. Message Templates
      if (data['messageTemplates'] != null) {
        final templates = (data['messageTemplates'] as List).cast<Map<String, dynamic>>();
        for (var t in templates) {
          try {
            await _service.db.into(_service.db.messageTemplates).insert(
              MessageTemplatesCompanion.insert(
                id: t['id'],
                hotelId: Value(hotelId),
                code: t['code'],
                language: t['language'],
                title: t['title'],
                body: t['body'],
                isCustom: Value(t['isCustom'] ?? false),
              ),
              mode: InsertMode.insertOrReplace,
            );
          } catch (e) {
            debugPrint('Error importing template ${t['id']}: $e');
          }
        }
      }

      // 9. Messages Log
      if (data['messagesLog'] != null) {
        final logs = (data['messagesLog'] as List).cast<Map<String, dynamic>>();
        for (var l in logs) {
          try {
            await _service.db.into(_service.db.messagesLog).insert(
              MessagesLogCompanion.insert(
                id: l['id'],
                hotelId: hotelId,
                guestId: Value(l['guestId']),
                templateCode: l['templateCode'],
                language: l['language'],
                renderedBody: l['renderedBody'],
                channel: l['channel'] ?? 'whatsapp_copy',
                createdAt: Value(DateTime.parse(l['createdAt'])),
              ),
              mode: InsertMode.insertOrReplace,
            );
          } catch (e) {
            debugPrint('Error importing message log ${l['id']}: $e');
          }
        }
      }

      // 10. Guest Documents
      if (data['guestDocuments'] != null) {
        final docs = (data['guestDocuments'] as List).cast<Map<String, dynamic>>();
        for (var d in docs) {
          try {
            await _service.db.into(_service.db.guestDocuments).insert(
              GuestDocumentsCompanion.insert(
                id: d['id'],
                guestId: d['guestId'],
                filePath: d['filePath'],
                description: Value(d['description']),
                createdAt: Value(DateTime.parse(d['createdAt'])),
              ),
              mode: InsertMode.insertOrReplace,
            );
          } catch (e) {
            debugPrint('Error importing guest document ${d['id']}: $e');
          }
        }
      }
    }
  }
}

enum BackupImportStatus {
  imported,
  cancelled,
  invalidFile,
  unsupportedVersion,
  exceedsFreePlan,
  failed,
}

class BackupImportResult {
  const BackupImportResult(
    this.status, {
    this.roomCount = 0,
    this.bookingCount = 0,
  });

  final BackupImportStatus status;

  /// Rooms / bookings the business would have after the import.
  final int roomCount;
  final int bookingCount;
}
