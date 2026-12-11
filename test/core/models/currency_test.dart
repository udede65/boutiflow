import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/core/models/entities.dart';

void main() {
  test('currency codes are unique and keep the original five', () {
    final codes = supportedCurrencies.map((c) => c.code).toList();
    expect(codes.toSet().length, codes.length);
    expect(codes, containsAll(['TRY', 'EUR', 'USD', 'GBP', 'RUB']));
    expect(codes, containsAll(['UAH', 'MYR', 'MXN']));
  });

  test('symbols resolve, unknown codes fall back to the code', () {
    expect(getCurrencySymbol('UAH'), '₴');
    expect(getCurrencySymbol('MYR'), 'RM');
    expect(getCurrencySymbol('TRY'), '₺');
    expect(getCurrencySymbol('XYZ'), 'XYZ');
  });

  test('PDF symbols avoid glyphs the PDF fonts may lack', () {
    expect(getPdfCurrencySymbol('EUR'), '€');
    expect(getPdfCurrencySymbol('TRY'), '₺');
    expect(getPdfCurrencySymbol('MYR'), 'RM ');
    expect(getPdfCurrencySymbol('UAH'), 'UAH ');
    expect(getPdfCurrencySymbol('KZT'), 'KZT ');
  });

  test('device region picks a sensible default currency', () {
    expect(defaultCurrencyForCountry('UA'), 'UAH');
    expect(defaultCurrencyForCountry('my'), 'MYR');
    expect(defaultCurrencyForCountry('TR'), 'TRY');
    expect(defaultCurrencyForCountry('DE'), 'EUR');
    expect(defaultCurrencyForCountry(null), 'EUR');
    expect(defaultCurrencyForCountry('ZZ'), 'EUR');
  });
}
