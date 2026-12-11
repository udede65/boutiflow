/// A deliberately conservative, offline draft parser. No storage or analytics.
class BookingMessageDraft {
  const BookingMessageDraft(
      {this.guestName,
      this.checkIn,
      this.checkOut,
      this.total,
      this.currency,
      this.phone,
      required this.reviewDates});
  final String? guestName;
  final DateTime? checkIn, checkOut;
  final double? total;
  final String? currency;

  /// Phone number found in the message, normalised to `+` and digits for
  /// international numbers or digits only for national numbers.
  final String? phone;
  final bool reviewDates;
  bool get hasFields =>
      guestName != null || checkIn != null || total != null || phone != null;
}

/// A day/month pair with an optional explicit year.
class _DayMonth {
  const _DayMonth(this.day, this.month, [this.year]);
  final int day;
  final int month;
  final int? year;
}

class BookingMessageParser {
  static const _months = [
    ['january', 'januar', 'jan', 'ocak', 'janvier', 'enero', 'января'],
    ['february', 'februar', 'feb', 'şubat', 'février', 'febrero', 'февраля'],
    ['march', 'märz', 'mär', 'mar', 'mart', 'mars', 'marzo', 'марта'],
    ['april', 'apr', 'nisan', 'avril', 'abril', 'апреля'],
    ['mayıs', 'may', 'mai', 'mayo', 'мая'],
    ['june', 'juni', 'jun', 'haziran', 'juin', 'junio', 'июня'],
    ['july', 'juli', 'jul', 'temmuz', 'juillet', 'julio', 'июля'],
    ['august', 'aug', 'ağustos', 'août', 'agosto', 'августа'],
    ['september', 'sept', 'sep', 'eylül', 'septembre', 'septiembre', 'сентября'],
    ['october', 'oktober', 'oct', 'okt', 'ekim', 'octobre', 'octubre', 'октября'],
    ['november', 'nov', 'kasım', 'novembre', 'noviembre', 'ноября'],
    ['december', 'dezember', 'dec', 'dez', 'aralık', 'décembre', 'diciembre', 'декабря'],
  ];

  static const _letters = r'a-zà-ÿäöüßçğışéèêáíóúñа-яё';
  static const _connector =
      r'(?:[–—-]|to|until|till|bis|au|al|до|ile|ve|and|und|et|y)';

  static final _monthLookup = <String, int>{
    for (var i = 0; i < _months.length; i++)
      for (final name in _months[i]) name: i + 1,
  };

  static String get _monthAlternation {
    final names = _monthLookup.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    return names.map(RegExp.escape).join('|');
  }

  /// Parses a free-form booking request. [now] makes year inference testable.
  static BookingMessageDraft parse(String message, {DateTime? now}) {
    final text = message.trim();
    final today = _dateOnly(now ?? DateTime.now());
    // Lowercase once; every span below is computed on this string so blanking
    // keeps indexes consistent.
    var work = text.toLowerCase();

    // 1. Phone numbers first so their digits are never read as dates.
    String? phone;
    final phones = <String>{};
    for (final pattern in _phonePatterns) {
      for (final m in pattern.allMatches(work)) {
        final normalised = _normalisePhone(m[0]!);
        if (normalised != null) phones.add(normalised);
      }
      work = _blank(work, pattern.allMatches(work).where(
          (m) => _normalisePhone(m[0]!) != null));
    }
    if (phones.length == 1) phone = phones.single;

    // 2. Blank money amounts so prices such as 12.05 EUR are not dates.
    work = _blank(
        work,
        RegExp(r'(?:€|\$|£|₺)\s*\d[\d.,]*|\d[\d.,]*\s*(?:eur|usd|gbp|try|myr|tl|€|\$|£|₺)(?![a-z])')
            .allMatches(work));

    final dates = _extractDates(work, today);
    final start = dates?.$1;
    final end = dates?.$2;

    String? name;
    final labelled = RegExp(
            r'^(?:guest|name|misafir|ad|isim|ad soyad|gast|nom|nombre|имя)\s*:\s*([^\n,;]+)',
            caseSensitive: false,
            multiLine: true)
        .firstMatch(text);
    final candidate =
        (labelled?[1] ?? text.split(RegExp(r'[,;\n]')).first).trim();
    // Never treat a greeting, sentence or number as a guest name.
    if (candidate.length <= 60 &&
        candidate.isNotEmpty &&
        !RegExp(r'[0-9:@/?!+]').hasMatch(candidate) &&
        candidate.split(RegExp(r'\s+')).length <= 4 &&
        !RegExp(
                r'^(hello|hi|hey|dear|merhaba|selam|iyi günler|hallo|guten tag|bonjour|hola|привет|здравствуйте)\b',
                caseSensitive: false)
            .hasMatch(candidate)) {
      name = candidate;
    }
    double? total;
    String? currency;
    // Prices must have an explicit total label AND unambiguous currency.
    final amounts = RegExp(
            r'(?<![a-zа-я])(?:total|toplam|gesamtpreis|montant total|итого|разом|всього|gesamtbetrag|gesamt)\s*[:=]?\s*(EUR|USD|GBP|TRY|MYR|UAH|RUB|€|\$|£|₺|₴|₽|грн|руб)?\s*([0-9]+(?:[.,][0-9]+)*)\s*(EUR|USD|GBP|TRY|MYR|UAH|RUB|€|\$|£|₺|₴|₽|грн|руб)?',
            caseSensitive: false)
        .allMatches(text)
        .toList();
    if (amounts.length == 1) {
      final m = amounts.single;
      String? code(String? c) => switch (c?.toUpperCase()) {
            '€' || 'EUR' => 'EUR',
            'USD' => 'USD',
            '£' || 'GBP' => 'GBP',
            '₺' || 'TRY' => 'TRY',
            'MYR' => 'MYR',
            '₴' || 'UAH' || 'ГРН' => 'UAH',
            '₽' || 'RUB' || 'РУБ' => 'RUB',
            _ => null,
          };
      final a = code(m[1]), b = code(m[3]);
      currency = a ?? b;
      if (a != null && b != null && a != b) currency = null;
      var number = m[2]!;
      if (number.contains(',') && number.contains('.')) {
        final decimal =
            number.lastIndexOf(',') > number.lastIndexOf('.') ? ',' : '.';
        final grouping = decimal == ',' ? '.' : ',';
        if (RegExp(
                '^[0-9]{1,3}(?:${RegExp.escape(grouping)}[0-9]{3})*${RegExp.escape(decimal)}[0-9]{2}\$')
            .hasMatch(number)) {
          number = number.replaceAll(grouping, '').replaceAll(decimal, '.');
        } else {
          number = '';
        }
      } else if (number.contains(',') || number.contains('.')) {
        // A single separator with three trailing digits is ambiguous.
        if (RegExp(r'^\d+[.,]\d{1,2}$').hasMatch(number)) {
          number = number.replaceAll(',', '.');
        } else {
          number = '';
        }
      }
      if (currency != null) total = double.tryParse(number);
      if (total != null && (!total.isFinite || total < 0)) total = null;
    }
    return BookingMessageDraft(
        guestName: name,
        checkIn: start,
        checkOut: end,
        total: total,
        currency: currency,
        phone: phone,
        reviewDates: start == null);
  }

  // ---------------------------------------------------------------------------
  // Dates
  // ---------------------------------------------------------------------------

  /// Returns a single unambiguous (checkIn, checkOut) pair, or null.
  static (DateTime, DateTime)? _extractDates(String input, DateTime today) {
    var work = input;
    final ranges = <(_DayMonth, _DayMonth)>[];
    final singles = <_DayMonth>[];
    var invalid = false;

    void collect(RegExp pattern,
        (_DayMonth, _DayMonth)? Function(RegExpMatch m) toRange) {
      final matches = pattern.allMatches(work).toList();
      for (final m in matches) {
        final range = toRange(m);
        if (range == null) {
          invalid = true;
        } else {
          ranges.add(range);
        }
      }
      work = _blank(work, matches);
    }

    // ISO dates always carry a year.
    final iso = RegExp(r'(?<!\d)(20\d{2}|2100)-(\d{2})-(\d{2})(?!\d)')
        .allMatches(work)
        .toList();
    for (final m in iso) {
      singles.add(_DayMonth(
          int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!)));
    }
    work = _blank(work, iso);

    final months = _monthAlternation;
    const suffix = r"(?:'[a-zçğıöşü]+)?\.?";
    final notLetter = '(?![$_letters])';
    const year = r'(?:\s*,?\s*(20\d{2}|2100))?';
    const ord = r'(?:st|nd|rd|th|er|e|º)?';

    // "28 July - 2 August 2027", "12 Temmuz'dan 15 Temmuz'a"
    collect(
        RegExp(
            '(?<![0-9])([0-9]{1,2})\\.?$ord\\s*($months)$notLetter$suffix$year\\s*$_connector?\\s*([0-9]{1,2})\\.?$ord\\s*($months)$notLetter$suffix$year(?![0-9])'),
        (m) => (
              _DayMonth(int.parse(m[1]!), _monthLookup[m[2]!]!,
                  _year(m[3])),
              _DayMonth(int.parse(m[4]!), _monthLookup[m[5]!]!,
                  _year(m[6])),
            ));
    // "12-15 July 2027", "12. bis 15. Juli", "12 to 15 julio"
    collect(
        RegExp(
            '(?<![0-9])([0-9]{1,2})\\.?$ord\\s*$_connector\\s*([0-9]{1,2})\\.?$ord\\s*($months)$notLetter$suffix$year(?![0-9])'),
        (m) {
      final month = _monthLookup[m[3]!]!;
      final y = _year(m[4]);
      return (
        _DayMonth(int.parse(m[1]!), month, y),
        _DayMonth(int.parse(m[2]!), month, y),
      );
    });
    // "July 12-15, 2027"
    collect(
        RegExp(
            '(?<![$_letters])($months)$notLetter\\.?\\s+([0-9]{1,2})$ord\\s*[–—-]\\s*([0-9]{1,2})$ord$year(?![0-9])'),
        (m) {
      final month = _monthLookup[m[1]!]!;
      final y = _year(m[4]);
      return (
        _DayMonth(int.parse(m[2]!), month, y),
        _DayMonth(int.parse(m[3]!), month, y),
      );
    });
    // "12-15.07.2027", "12.-15.07."
    collect(
        RegExp(
            r'(?<![\d.,/])(\d{1,2})\.?\s*[–—-]\s*(\d{1,2})[./](\d{1,2})(?:[./](\d{4}|\d{2}))?\.?(?!\d|,\d|[./]\d)'),
        (m) {
      final month = int.parse(m[3]!);
      final y = _year(m[4]);
      return (
        _DayMonth(int.parse(m[1]!), month, y),
        _DayMonth(int.parse(m[2]!), month, y),
      );
    });

    // Single named dates: "15 July", "July 15, 2027".
    for (final pattern in [
      RegExp(
          '(?<![0-9])([0-9]{1,2})\\.?$ord\\s*($months)$notLetter$suffix$year(?![0-9])'),
      RegExp(
          '(?<![$_letters])($months)$notLetter\\.?\\s+([0-9]{1,2})$ord$year(?![0-9])'),
    ]) {
      final matches = pattern.allMatches(work).toList();
      for (final m in matches) {
        final dayFirst = int.tryParse(m[1]!) != null;
        singles.add(dayFirst
            ? _DayMonth(
                int.parse(m[1]!), _monthLookup[m[2]!]!, _year(m[3]))
            : _DayMonth(
                int.parse(m[2]!), _monthLookup[m[1]!]!, _year(m[3])));
      }
      work = _blank(work, matches);
    }

    // Numeric dd.mm / dd/mm / dd-mm with optional year (same separator).
    final numeric = RegExp(
            r'(?<![\d.,/])(\d{1,2})([./-])(\d{1,2})(?:\2(\d{4}|\d{2}))?\.?(?!\d|,\d|[./]\d)')
        .allMatches(work)
        .toList();
    for (final m in numeric) {
      final day = int.parse(m[1]!);
      final month = int.parse(m[3]!);
      if (month < 1 || month > 12 || day < 1 || day > 31) {
        // Times like 14.30 or scores are not dates; ignore them.
        continue;
      }
      singles.add(_DayMonth(day, month, _year(m[4])));
    }

    if (invalid) return null;

    (_DayMonth, _DayMonth)? chosen;
    if (ranges.length == 1 && singles.isEmpty) {
      chosen = ranges.single;
    } else if (ranges.isEmpty && singles.length == 2) {
      chosen = (singles[0], singles[1]);
    } else if (ranges.isEmpty && singles.length == 1) {
      final nights = RegExp(
              r'(?<!\d)(\d{1,2})\s*(?:nights?|gece|nächte|nacht|nuits?|noches?|ноч[а-я]*)')
          .allMatches(input)
          .toList();
      if (nights.length == 1) {
        final n = int.parse(nights.single[1]!);
        final start = _resolveStart(singles.single, today);
        if (start == null || n < 1) return null;
        return (start, DateTime(start.year, start.month, start.day + n));
      }
    }
    if (chosen == null) return null;
    return _resolveRange(chosen.$1, chosen.$2, today);
  }

  static int? _year(String? raw) {
    if (raw == null) return null;
    final value = int.parse(raw);
    return raw.length == 2 ? 2000 + value : value;
  }

  static DateTime? _checked(int y, int m, int d) {
    if (y < 2000 || y > 2100) return null;
    final v = DateTime(y, m, d);
    return v.year == y && v.month == m && v.day == d ? v : null;
  }

  /// Next upcoming occurrence (today counts) when the year is missing.
  static DateTime? _resolveStart(_DayMonth start, DateTime today) {
    if (start.year != null) {
      return _checked(start.year!, start.month, start.day);
    }
    final thisYear = _checked(today.year, start.month, start.day);
    if (thisYear != null && !thisYear.isBefore(today)) return thisYear;
    return _checked(today.year + 1, start.month, start.day);
  }

  static (DateTime, DateTime)? _resolveRange(
      _DayMonth a, _DayMonth b, DateTime today) {
    DateTime? start, end;
    if (a.year != null && b.year != null) {
      start = _checked(a.year!, a.month, a.day);
      end = _checked(b.year!, b.month, b.day);
    } else if (a.year != null) {
      start = _checked(a.year!, a.month, a.day);
      if (start == null) return null;
      end = _checked(a.year!, b.month, b.day);
      if (end != null && !end.isAfter(start)) {
        end = _checked(a.year! + 1, b.month, b.day);
      }
    } else if (b.year != null) {
      end = _checked(b.year!, b.month, b.day);
      if (end == null) return null;
      start = _checked(b.year!, a.month, a.day);
      if (start != null && !end.isAfter(start)) {
        start = _checked(b.year! - 1, a.month, a.day);
      }
    } else {
      start = _resolveStart(a, today);
      if (start == null) return null;
      end = _checked(start.year, b.month, b.day);
      if (end != null && !end.isAfter(start)) {
        end = _checked(start.year + 1, b.month, b.day);
      }
    }
    if (start == null || end == null || !end.isAfter(start)) return null;
    // A stay longer than a year is almost certainly a misread.
    if (end.difference(start).inDays > 366) return null;
    return (start, end);
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  // ---------------------------------------------------------------------------
  // Phones
  // ---------------------------------------------------------------------------

  static final _phonePatterns = () {
    // A digit group must not be the day of a date ("12.07", "12 July") or a
    // quantity ("3 nights", "2 adults"), otherwise it belongs to the message.
    final guard = '(?![./]\\d)(?!\\.?\\s*(?:$_monthAlternation|$_units)(?![$_letters]))';
    final group = '(?:[\\s\\-]?\\(?\\d{1,5}\\)?$guard)';
    return [
      // International: +90 532 123 45 67, +44 (0)7700 900123, 0049-151-2345678
      RegExp('(?<![\\d+])(?:\\+|00)\\d{1,3}(?:[\\s\\-]?\\(0\\))?$group{1,6}(?!\\d)'),
      // National numbers starting with 0: 0532 123 45 67, 0151 2345678
      RegExp('(?<![\\d+])0\\d{2,4}$guard(?:[\\s\\-]?\\d{2,4}$guard){1,4}(?!\\d)'),
    ];
  }();

  static const _units =
      r'nights?|gece|nächte|nacht|nuits?|noches?|ноч|people|persons?|adults?|guests?|kişi|yetişkin|personen|erwachsene|pers|adultes|personas|adultos|чел';

  static String? _normalisePhone(String raw) {
    final trimmed = raw.trim();
    final hasPlus = trimmed.startsWith('+') || trimmed.startsWith('00');
    var digits = trimmed.replaceAll('(0)', '').replaceAll(RegExp(r'\D'), '');
    if (trimmed.startsWith('00')) digits = digits.substring(2);
    if (hasPlus) {
      if (digits.length < 8 || digits.length > 15) return null;
      return '+$digits';
    }
    if (digits.length < 10 || digits.length > 11) return null;
    return digits;
  }

  static String _blank(String source, Iterable<Match> matches) {
    final list = matches.toList();
    if (list.isEmpty) return source;
    final buffer = StringBuffer();
    var last = 0;
    for (final m in list) {
      if (m.start < last) continue;
      buffer
        ..write(source.substring(last, m.start))
        ..write(' ' * (m.end - m.start));
      last = m.end;
    }
    buffer.write(source.substring(last));
    return buffer.toString();
  }
}
