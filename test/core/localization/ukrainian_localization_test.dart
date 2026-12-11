import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/core/localization/app_localizations.dart';

/// Guards the Ukrainian translation: both localization maps must expose
/// exactly the English key set, and every translated string must keep the
/// same `{placeholder}` tokens as its English source.
void main() {
  final source =
      File('lib/core/localization/app_localizations.dart').readAsStringSync();

  test('uk is a supported app language', () {
    expect(supportedLanguageCodes, contains('uk'));
    expect(AppLocalizations.languageLabel('uk'), 'Українська');
    expect(
      const AppLocalizationsDelegate().isSupported(const Locale('uk')),
      isTrue,
    );
  });

  for (final mapName in ['_localizedValues', '_extendedLocalizedValues']) {
    group(mapName, () {
      // Parsed lazily so a parse failure is reported by the test itself.
      late final locales =
          _parseLocaleBlocks(_extractConstMap(source, mapName));

      test('uk has exactly the same keys as en', () {
        final en = locales['en'];
        final uk = locales['uk'];
        expect(en, isNotNull, reason: 'en block missing in $mapName');
        expect(uk, isNotNull, reason: 'uk block missing in $mapName');

        final missing = en!.keys.toSet().difference(uk!.keys.toSet());
        final extra = uk.keys.toSet().difference(en.keys.toSet());
        expect(missing, isEmpty, reason: 'uk is missing keys in $mapName');
        expect(extra, isEmpty, reason: 'uk has unknown keys in $mapName');
      });

      test('uk keeps every placeholder of the en source', () {
        final en = locales['en']!;
        final uk = locales['uk']!;
        final mismatches = <String>[];
        for (final entry in en.entries) {
          final translated = uk[entry.key];
          if (translated == null) continue;
          final expected = _placeholders(entry.value);
          final actual = _placeholders(translated);
          if (!_sameTokens(expected, actual)) {
            mismatches.add('${entry.key}: $expected != $actual');
          }
        }
        expect(mismatches, isEmpty);
      });

      test('uk values are non-empty', () {
        final empty = locales['uk']!
            .entries
            .where((entry) => entry.value.trim().isEmpty)
            .map((entry) => entry.key);
        expect(empty, isEmpty);
      });
    });
  }

  test('uk lookups resolve to Ukrainian copy, not the English fallback', () {
    final uk = AppLocalizations(const Locale('uk'));
    expect(uk.t('bookings'), 'Бронювання');
    expect(uk.t('checkIn'), 'Заїзд');
    expect(uk.t('checkOut'), 'Виїзд');
    expect(
      uk.tf('checkInReminderTitle', {'guest': 'Олена'}),
      'Заїзд сьогодні: Олена',
    );
    expect(uk.upper('chooseLanguageTitle'), 'ОБЕРІТЬ МОВУ');
  });
}

final _placeholderPattern = RegExp(r'\{(\w+)\}');

List<String> _placeholders(String value) =>
    _placeholderPattern.allMatches(value).map((m) => m[1]!).toList()..sort();

bool _sameTokens(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

String _extractConstMap(String source, String mapName) {
  final declaration = source.indexOf('static const $mapName');
  if (declaration < 0) throw StateError('$mapName not found');
  final start = source.indexOf('{', declaration);
  final end = _matchingBrace(source, start);
  return source.substring(start + 1, end);
}

/// Index of the `}` closing the `{` at [open], skipping string literals.
int _matchingBrace(String text, int open) {
  var depth = 0;
  String? quote;
  for (var i = open; i < text.length; i++) {
    final char = text[i];
    if (quote != null) {
      if (char == r'\') {
        i++;
      } else if (char == quote) {
        quote = null;
      }
      continue;
    }
    if (char == "'" || char == '"') {
      quote = char;
    } else if (char == '{') {
      depth++;
    } else if (char == '}') {
      depth--;
      if (depth == 0) return i;
    }
  }
  throw StateError('Unbalanced braces starting at $open');
}

/// Parses `'xx': { 'key': 'value' 'more', ... }` blocks into decoded strings.
Map<String, Map<String, String>> _parseLocaleBlocks(String mapBody) {
  final result = <String, Map<String, String>>{};
  final localeStart = RegExp(r"'([a-z]{2})'\s*:\s*\{");
  var offset = 0;
  while (true) {
    final match = localeStart.firstMatch(mapBody.substring(offset));
    if (match == null) break;
    final open = offset + match.end - 1;
    final close = _matchingBrace(mapBody, open);
    result[match[1]!] = _parseEntries(mapBody.substring(open + 1, close));
    offset = close + 1;
  }
  return result;
}

Map<String, String> _parseEntries(String body) {
  final entries = <String, String>{};
  var i = 0;

  void skipWhitespace() {
    while (i < body.length) {
      if (body.startsWith('//', i)) {
        final newline = body.indexOf('\n', i);
        i = newline == -1 ? body.length : newline;
      } else if (body[i].trim().isEmpty) {
        i++;
      } else {
        break;
      }
    }
  }

  String readString() {
    final quote = body[i];
    if (quote != "'" && quote != '"') {
      throw StateError('Expected a string literal at: ${body.substring(i)}');
    }
    i++;
    final buffer = StringBuffer();
    while (body[i] != quote) {
      if (body[i] == r'\') {
        final next = body[i + 1];
        buffer.write(next == 'n' ? '\n' : next);
        i += 2;
      } else {
        buffer.write(body[i]);
        i++;
      }
    }
    i++;
    return buffer.toString();
  }

  while (true) {
    skipWhitespace();
    if (i >= body.length) break;
    final key = readString();
    skipWhitespace();
    if (body[i] != ':') throw StateError('Expected ":" after "$key"');
    i++;
    skipWhitespace();
    final value = StringBuffer();
    while (i < body.length && (body[i] == "'" || body[i] == '"')) {
      value.write(readString());
      skipWhitespace();
    }
    entries[key] = value.toString();
    if (i < body.length && body[i] == ',') i++;
  }
  return entries;
}
