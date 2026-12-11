import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:icalendar_parser/icalendar_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/models/entities.dart';

class IcalImportService {
  final http.Client _client;
  final _refreshing = <String>{};

  Future<T?> runRoomRefresh<T>(String roomId, Future<T> Function() refresh) async {
    if (!_refreshing.add(roomId)) return null;
    try {
      return await refresh();
    } finally {
      _refreshing.remove(roomId);
    }
  }

  Future<bool> isAutoRefreshEnabled(String roomId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('ical_auto_refresh_$roomId') ?? false;
  }

  Future<void> setAutoRefreshEnabled(String roomId, bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ical_auto_refresh_$roomId', enabled);
  }
  static const String _icalUrlsKey = 'ical_urls';

  IcalImportService({http.Client? client}) : _client = client ?? http.Client();

  /// Save iCal URL for a specific room
  Future<void> saveIcalUrl(String roomId, String url) async {
    final prefs = await SharedPreferences.getInstance();
    final urlsJson = prefs.getString(_icalUrlsKey) ?? '{}';
    final urls = Map<String, String>.from(jsonDecode(urlsJson));
    urls[roomId] = url;
    await prefs.setString(_icalUrlsKey, jsonEncode(urls));
  }

  /// Get saved iCal URL for a room
  Future<String?> getIcalUrl(String roomId) async {
    final prefs = await SharedPreferences.getInstance();
    final urlsJson = prefs.getString(_icalUrlsKey) ?? '{}';
    final urls = Map<String, String>.from(jsonDecode(urlsJson));
    return urls[roomId];
  }

  /// Get all saved iCal URLs
  Future<Map<String, String>> getAllIcalUrls() async {
    final prefs = await SharedPreferences.getInstance();
    final urlsJson = prefs.getString(_icalUrlsKey) ?? '{}';
    return Map<String, String>.from(jsonDecode(urlsJson));
  }

  /// Remove iCal URL for a room
  Future<void> removeIcalUrl(String roomId) async {
    final prefs = await SharedPreferences.getInstance();
    final urlsJson = prefs.getString(_icalUrlsKey) ?? '{}';
    final urls = Map<String, String>.from(jsonDecode(urlsJson));
    urls.remove(roomId);
    await prefs.setString(_icalUrlsKey, jsonEncode(urls));
    await prefs.remove(_refreshKey(roomId));
    await prefs.remove('ical_auto_refresh_$roomId');
  }

  String _refreshKey(String roomId) => 'ical_refresh_$roomId';

  Future<({DateTime at, int conflicts})?> getLastRefresh(String roomId, String url) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_refreshKey(roomId));
    if (raw == null) return null;
    final value = jsonDecode(raw) as Map<String, dynamic>;
    if (value['url'] != url) return null;
    final at = DateTime.tryParse(value['at'] as String? ?? '')?.toLocal();
    return at == null ? null : (at: at, conflicts: value['conflicts'] as int? ?? 0);
  }

  Future<void> saveRefresh(String roomId, String url, DateTime at, int conflicts, {bool saveLinkedUrl = true}) async {
    final prefs = await SharedPreferences.getInstance();
    if (saveLinkedUrl) {
      await saveIcalUrl(roomId, url);
    } else if (await getIcalUrl(roomId) != url) {
      return;
    }
    await prefs.setString(
      _refreshKey(roomId),
      jsonEncode({'url': url, 'at': at.toUtc().toIso8601String(), 'conflicts': conflicts}),
    );
  }

  String calendarSource(String url) {
    final host = _calendarUri(url)?.host.toLowerCase() ?? '';
    if (host.split('.').contains('airbnb')) return 'airbnb';
    if (host == 'booking.com' || host.endsWith('.booking.com')) {
      return 'booking_com';
    }
    if (host.split('.').contains('expedia')) return 'expedia';
    return 'external';
  }

  Uri? _calendarUri(String url) => Uri.tryParse(
    url.trim().replaceFirst(RegExp(r'^webcal://', caseSensitive: false), 'https://'),
  );

  /// Fetches an iCal file from the given [url] and parses it into a list of
  /// [Booking] objects for the provided [room].
  Future<List<Booking>> fetchAndParseIcal(String url, Room room) async {
    final uri = _calendarUri(url);
    if (uri == null || !['https', 'http'].contains(uri.scheme) || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
      throw const FormatException('Use an HTTP or HTTPS calendar URL');
    }
    final response = await _client.get(uri).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw Exception('Failed to fetch calendar: ${response.statusCode}');
    }

    final body = response.body.trim();
    if (!body.startsWith('BEGIN:VCALENDAR') || !body.endsWith('END:VCALENDAR')) {
      throw const FormatException('Invalid calendar file');
    }
    final iCalendar = ICalendar.fromString(body);
    final bookings = <Booking>[];

    // iCalendar.data is a List of component maps. Look for VEVENT entries.
    for (final component in iCalendar.data) {
      if (component['type'] == 'VEVENT') {
        final map = component;
        final dtStart = _parseIcalDate(map['dtstart']);
        final dtEnd = _parseIcalDate(map['dtend']);
        final uid = map['uid'] as String?;
        if (map['status']?.toString().toUpperCase() == 'CANCELLED') continue;
        final summary = map['summary'] as String? ?? 'External Booking';
        final description = map['description'] as String?;

        if (dtStart != null && dtEnd != null && dtStart.isBefore(dtEnd)) {
          bookings.add(Booking(
            id: uid ?? jsonEncode([dtStart.toIso8601String(), dtEnd.toIso8601String(), summary]),
            room: room,
            guest: Guest(
              id: 'ext_${(uid ?? summary).hashCode}',
              name: summary,
              languageCode: 'en',
              notes: description,
            ),
            checkIn: dtStart,
            checkOut: dtEnd,
            status: BookingStatus.reserved,
            source: 'external',
            priceTotal: 0.0,
          ));
        }
      }
    }

    return bookings;
  }

  /// Check if dates overlap with existing bookings
  bool hasConflict(Booking newBooking, List<Booking> existingBookings) {
    for (final existing in existingBookings) {
      if (existing.room.id != newBooking.room.id) continue;
      if (existing.id == newBooking.id) continue; // Same booking
      
      // Check overlap
      if (newBooking.checkIn.isBefore(existing.checkOut) &&
          newBooking.checkOut.isAfter(existing.checkIn)) {
        return true;
      }
    }
    return false;
  }

  DateTime? _parseIcalDate(dynamic dateData) {
    if (dateData == null) return null;
    if (dateData is IcsDateTime) {
      return dateData.toDateTime();
    } else if (dateData is String) {
      try {
        return DateTime.parse(dateData);
      } catch (_) {
        return null;
      }
    }
    return null;
  }
}

final icalImportServiceProvider = IcalImportService();

final _blockSummaryPattern = RegExp(
  r'not available|unavailable|\bblocked\b|\bclosed\b',
  caseSensitive: false,
);

/// True for summaries OTAs use for blocked dates rather than guests, e.g.
/// "Airbnb (Not available)", "CLOSED - Not available" or "Blocked".
bool isCalendarBlockSummary(String? summary) {
  final text = summary?.trim() ?? '';
  return text.isNotEmpty && _blockSummaryPattern.hasMatch(text);
}

/// Imported blocks are stored as unpriced bookings (guest name = summary) so
/// they keep blocking availability; reports exclude them from booking counts,
/// revenue and source statistics.
bool isCalendarBlock({
  required String source,
  required double? priceTotal,
  required String? guestName,
}) =>
    source != 'direct' &&
    (priceTotal == null || priceTotal == 0) &&
    isCalendarBlockSummary(guestName);
