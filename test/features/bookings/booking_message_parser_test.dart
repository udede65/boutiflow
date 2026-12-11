import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/features/bookings/services/booking_message_parser.dart';

void main() {
  for (final month in ['July', 'Temmuz', 'Juli', 'juillet', 'julio', 'июля']) {
    test('explicit year and month: $month', () {
      final d = BookingMessageParser.parse(
          'John, 12–15 $month 2027, total 450 EUR, deposit 100 EUR');
      expect(d.guestName, 'John');
      expect(d.checkIn, DateTime(2027, 7, 12));
      expect(d.checkOut, DateTime(2027, 7, 15));
      expect(d.total, 450);
      expect(d.currency, 'EUR');
    });
  }
  test('ISO year rollover and labelled name', () {
    final d = BookingMessageParser.parse(
        'Guest: John Smith\n2026-12-30 to 2027-01-02\ntotal MYR 0');
    expect(d.guestName, 'John Smith');
    expect(d.checkOut, DateTime(2027, 1, 2));
    expect(d.total, 0);
    expect(d.currency, 'MYR');
  });
  for (final dates in [
    '2027-02-30 to 2027-03-02',
    '2027-07-15 to 2027-07-12',
    '2027-07-15 to 2027-07-15',
    '31.02 - 03.03',
    '12.07 or 15.07 or 18.07',
    '2027-01-01 2027-01-02 2027-01-03',
    '12–15 July 2027 or 20–22 August 2027',
  ]) {
    test('does not guess $dates', () {
      final d = BookingMessageParser.parse('John, $dates');
      expect(d.checkIn, isNull);
      expect(d.checkOut, isNull);
      expect(d.reviewDates, isTrue);
    });
  }
  for (final amount in ['1.250,50 EUR', '1,250.50 EUR']) {
    test(
        'localized money $amount',
        () => expect(
            BookingMessageParser.parse('John, total $amount').total, 1250.50));
  }
  for (final amount in [
    '1,250 EUR',
    '1.250 EUR',
    '450',
    '450 \$',
    'EUR 450 USD',
    '12.34,56 EUR'
  ]) {
    test(
        'rejects ambiguous money $amount',
        () => expect(
            BookingMessageParser.parse('John, total $amount').total, isNull));
  }
  test('never mistakes a phone number or deposit for total', () {
    expect(BookingMessageParser.parse('John, subtotal 450 EUR').total, isNull);
    expect(
        BookingMessageParser.parse('John, +49 151234567, deposit 100 EUR')
            .total,
        isNull);
    expect(BookingMessageParser.parse('Hello, can I book?').guestName, isNull);
    expect(BookingMessageParser.parse('').hasFields, isFalse);
  });

  group('real-world messages', () {
    final now = DateTime(2026, 12, 6);
    BookingMessageDraft parse(String m) =>
        BookingMessageParser.parse(m, now: now);

    test('Turkish request with month name range and mobile number', () {
      final d = parse(
          'Merhaba, 12-15 Temmuz için 2 kişilik oda istiyorum. Ahmet Yılmaz 0532 123 45 67');
      expect(d.checkIn, DateTime(2027, 7, 12));
      expect(d.checkOut, DateTime(2027, 7, 15));
      expect(d.phone, '05321234567');
      expect(d.guestName, isNull);
      expect(d.reviewDates, isFalse);
    });

    test('Turkish numeric dates without year and +90 number', () {
      final d = parse(
          'Mehmet Demir\n20.08 - 23.08 arası 1 oda lütfen\nTel: +90 532 765 43 21');
      expect(d.guestName, 'Mehmet Demir');
      expect(d.checkIn, DateTime(2027, 8, 20));
      expect(d.checkOut, DateTime(2027, 8, 23));
      expect(d.phone, '+905327654321');
    });

    test('Turkish suffixed month names', () {
      final d = parse("Ayşe Kaya, 28 Haziran'dan 2 Temmuz'a kadar");
      expect(d.guestName, 'Ayşe Kaya');
      expect(d.checkIn, DateTime(2027, 6, 28));
      expect(d.checkOut, DateTime(2027, 7, 2));
    });

    test('German request with dd.mm. dates and +49 number', () {
      final d = parse(
          'Hallo, wir möchten vom 3.8. bis 7.8. ein Zimmer buchen. Tel. +49 151 2345 6789');
      expect(d.checkIn, DateTime(2027, 8, 3));
      expect(d.checkOut, DateTime(2027, 8, 7));
      expect(d.phone, '+4915123456789');
    });

    test('German named range with explicit year', () {
      final d = parse('Gast: Anna Müller\n12. bis 15. Juli 2027, Gesamt 450 EUR');
      expect(d.guestName, 'Anna Müller');
      expect(d.checkIn, DateTime(2027, 7, 12));
      expect(d.checkOut, DateTime(2027, 7, 15));
      expect(d.total, 450);
      expect(d.currency, 'EUR');
    });

    test('German national mobile number', () {
      final d = parse('Jonas Weber, 01.05.2027-04.05.2027, 0151 2345678');
      expect(d.checkIn, DateTime(2027, 5, 1));
      expect(d.checkOut, DateTime(2027, 5, 4));
      expect(d.phone, '01512345678');
    });

    test('English dd/mm range with UK number', () {
      final d = parse(
          "Hi, I'd like to book 12/08 - 15/08 for 2 adults. My number is +44 7700 900123");
      expect(d.checkIn, DateTime(2027, 8, 12));
      expect(d.checkOut, DateTime(2027, 8, 15));
      expect(d.phone, '+447700900123');
    });

    test('English month-first range without year', () {
      final d = parse('Sarah Jones, July 12-15, total 300 GBP');
      expect(d.guestName, 'Sarah Jones');
      expect(d.checkIn, DateTime(2027, 7, 12));
      expect(d.checkOut, DateTime(2027, 7, 15));
      expect(d.total, 300);
      expect(d.currency, 'GBP');
    });

    test('hryvnia and ruble totals are recognised', () {
      final uah = parse('Олена, 12-15 липня, разом 2400 грн');
      expect(uah.total, 2400);
      expect(uah.currency, 'UAH');
      final rub = parse('Иван, итого 5000 ₽');
      expect(rub.total, 5000);
      expect(rub.currency, 'RUB');
    });

    test('date range without year infers the next upcoming occurrence', () {
      final d = parse('John, 12-15 July');
      expect(d.checkIn, DateTime(2027, 7, 12));
      expect(d.checkOut, DateTime(2027, 7, 15));
    });

    test('later this year stays in the current year', () {
      final d = parse('John, 20.12 - 22.12');
      expect(d.checkIn, DateTime(2026, 12, 20));
      expect(d.checkOut, DateTime(2026, 12, 22));
    });

    test('range across new year rolls the check-out year', () {
      final d = parse('John, 30/12 - 02/01');
      expect(d.checkIn, DateTime(2026, 12, 30));
      expect(d.checkOut, DateTime(2027, 1, 2));
    });

    test('dd-mm dates with year and shared-month numeric range', () {
      var d = parse('John, 03-04-2027 to 06-04-2027');
      expect(d.checkIn, DateTime(2027, 4, 3));
      expect(d.checkOut, DateTime(2027, 4, 6));
      d = parse('John, 12-15.07.2027');
      expect(d.checkIn, DateTime(2027, 7, 12));
      expect(d.checkOut, DateTime(2027, 7, 15));
    });

    test('single date with number of nights', () {
      final d = parse('John, arriving 14 March for 3 nights');
      expect(d.checkIn, DateTime(2027, 3, 14));
      expect(d.checkOut, DateTime(2027, 3, 17));
    });

    test('phone digits and prices are never read as dates', () {
      final d = parse('John, +90 532 123 45 67, 12.07-15.07, total 12.05 EUR');
      expect(d.phone, '+905321234567');
      expect(d.checkIn, DateTime(2027, 7, 12));
      expect(d.checkOut, DateTime(2027, 7, 15));
      expect(d.total, 12.05);
    });

    test('phone followed directly by a date keeps both', () {
      final d = parse('John +44 7700 900123 12 July - 15 July');
      expect(d.phone, '+447700900123');
      expect(d.checkIn, DateTime(2027, 7, 12));
      expect(d.checkOut, DateTime(2027, 7, 15));
    });

    test('times are not dates', () {
      final d = parse('John, check-in 14.30, 05.01 - 08.01');
      expect(d.checkIn, DateTime(2027, 1, 5));
      expect(d.checkOut, DateTime(2027, 1, 8));
    });

    test('two different phone numbers are ambiguous', () {
      final d = parse('John, +44 7700 900123 or +44 7700 900456');
      expect(d.phone, isNull);
    });
  });
}
