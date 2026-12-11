import 'dart:math';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import '../../core/theme/neo_brutalist_theme.dart';
import '../../core/localization/app_localizations.dart';
import 'ocr_preferences.dart';
import 'review_service.dart';
import 'posthog_service.dart';

class OcrScanResult {
  final String name;
  final String? phone;
  final String? nationalId;
  final String? email;
  final DateTime? birthDate;
  final String? gender;

  const OcrScanResult({
    required this.name,
    this.phone,
    this.nationalId,
    this.email,
    this.birthDate,
    this.gender,
  });
}

class OcrScannerService {
  static bool _isCommonNoise(String text) {
    final lower = text.toLowerCase();
    final noiseKeywords = [
      'türkiye',
      'cumhuriyet',
      'kimlik',
      'kart',
      'republic',
      'turkey',
      'identity',
      'card',
      'nüfus',
      'cüzdan',
      't.c.',
      'doğum',
      'date',
      'birth',
      'seri',
      'serial',
      'uyruğ',
      'nationality',
      'cinsiyet',
      'sex',
      'valid',
      'until',
      'son',
      'geçerlilik',
      'imza',
      'signature',
      'bakanlığ',
      'mrz',
      'kisi',
      'no',
      'pasaport',
      'passport'
    ];
    for (final kw in noiseKeywords) {
      if (lower.contains(kw)) return true;
    }
    return false;
  }

  static String? cleanNameCandidate(String line) {
    String cleaned = line
        .toUpperCase()
        .replaceAll(RegExp(r'[()\[\]{}:;\-_=.\/\\<>*#$%\^&@!|?~`+"]'), ' ')
        .replaceAll(
          RegExp(
            r'\b(SOYADI|SOYAD|SURNAME|NACHNAME|NOM|APELLIDO|ADI|GIVEN\s*NAMES?|VORNAME|PRÉNOM|NOMBRE|NAME|SERI|NO|TC|TCKN|TR)\b',
          ),
          ' ',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    // Filter out single-character junk tokens like "(S)" or stray "S" if there are longer valid words
    final words = cleaned.split(' ').where((w) => w.isNotEmpty).toList();
    final validWords = words.where((w) => w.length >= 2).toList();
    if (validWords.isNotEmpty) {
      cleaned = validWords.join(' ');
    } else {
      cleaned = words.join(' ');
    }

    if (cleaned.length >= 2 && !RegExp(r'\d').hasMatch(cleaned)) {
      return cleaned;
    }
    return null;
  }

  static bool isValidTcNo(String tc) {
    if (tc.length != 11) return false;
    if (tc.startsWith('0')) return false;
    if (!RegExp(r'^\d+$').hasMatch(tc)) return false;

    final digits = tc.split('').map(int.parse).toList();

    final sumOdd = digits[0] + digits[2] + digits[4] + digits[6] + digits[8];
    final sumEven = digits[1] + digits[3] + digits[5] + digits[7];

    final digit10 = (sumOdd * 7 - sumEven) % 10;
    if (digit10 != digits[9]) return false;

    final sum10 = digits.take(10).reduce((a, b) => a + b);
    if (sum10 % 10 != digits[10]) return false;

    return true;
  }

  static Future<bool> showOcrConsentDialog(BuildContext context) async {
    final l10n = context.l10n;

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          backgroundColor: NeoBrutalistTheme.cream,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: NeoBrutalistTheme.black, width: 3),
          ),
          title: Text(
            l10n.t('ocrConsentDialogTitle'),
            style: NeoBrutalistTheme.titleLarge,
          ),
          content: Text(
            l10n.t('ocrConsentDialogBody'),
            style: NeoBrutalistTheme.bodyMedium,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                l10n.t('ocrConsentDialogDeny'),
                style: NeoBrutalistTheme.labelLarge.copyWith(color: NeoBrutalistTheme.grey),
              ),
            ),
            GestureDetector(
              onTap: () => Navigator.of(context).pop(true),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.green),
                child: Text(
                  l10n.t('ocrConsentDialogAccept'),
                  style: NeoBrutalistTheme.labelLarge.copyWith(color: NeoBrutalistTheme.white),
                ),
              ),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }

  static Future<OcrScanResult?> scanIdCard(BuildContext context) async {
    final consentGranted = await OcrPreferences.isConsentGranted();
    if (!context.mounted) return null;
    if (!consentGranted) {
      final userConsent = await showOcrConsentDialog(context);
      if (!userConsent) {
        return null;
      }
      await OcrPreferences.setConsentGranted(true);
    }

    if (!context.mounted) return null;
    final l10n = context.l10n;
    final isTurkish = l10n.locale.languageCode == 'tr';

    final ImageSource? source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: NeoBrutalistTheme.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        side: BorderSide(color: NeoBrutalistTheme.black, width: 3),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                isTurkish ? 'Kimlik Fotoğrafı Kaynağı' : 'ID Photo Source',
                style: NeoBrutalistTheme.titleMedium,
              ),
              const SizedBox(height: 20),
              GestureDetector(
                onTap: () => Navigator.of(context).pop(ImageSource.camera),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.purple),
                  child: Center(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.camera_alt_rounded, color: NeoBrutalistTheme.white),
                        const SizedBox(width: 8),
                        Text(
                          isTurkish ? 'Kamera ile Fotoğraf Çek' : 'Take with Camera',
                          style: NeoBrutalistTheme.labelLarge.copyWith(color: NeoBrutalistTheme.white),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () => Navigator.of(context).pop(ImageSource.gallery),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.white),
                  child: Center(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.photo_library_rounded, color: NeoBrutalistTheme.black),
                        const SizedBox(width: 8),
                        Text(
                          isTurkish ? 'Galeriden Fotoğraf Seç' : 'Choose from Gallery',
                          style: NeoBrutalistTheme.labelLarge.copyWith(color: NeoBrutalistTheme.black),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );

    if (source == null || !context.mounted) return null;

    final XFile? pickedFile;
    try {
      pickedFile = await ImagePicker().pickImage(source: source);
    } catch (_) {
      if (context.mounted) _showScanFailure(context);
      return null;
    }
    if (pickedFile == null || !context.mounted) return null;

    final navigator = Navigator.of(context, rootNavigator: true);
    final progress = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      builder: (context) {
        return AlertDialog(
          backgroundColor: NeoBrutalistTheme.cream,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: NeoBrutalistTheme.black, width: 3),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 16),
              const CircularProgressIndicator(color: NeoBrutalistTheme.purple),
              const SizedBox(height: 24),
              Text(
                isTurkish ? 'Kimlik Fotoğrafı Analiz Ediliyor...' : 'Analyzing ID Photo...',
                style: NeoBrutalistTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                isTurkish ? 'Metinler taranıyor, lütfen bekleyin.' : 'Extracting texts, please wait.',
                style: NeoBrutalistTheme.bodyMedium.copyWith(color: NeoBrutalistTheme.grey),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );

    navigator.push(progress);
    OcrScanResult? scanResult;
    TextRecognizer? recognizer;
    try {
      recognizer = TextRecognizer(script: TextRecognitionScript.latin);
      final recognized = await recognizer.processImage(
        InputImage.fromFilePath(pickedFile.path),
      );
      if (recognized.text.trim().isNotEmpty) {
        final parsed = parseOcrText(
          fullText: recognized.text,
          lines: [
            for (final block in recognized.blocks)
              for (final line in block.lines) line.text.trim(),
          ],
          isTurkish: isTurkish,
        );
        if (parsed.name.isNotEmpty || (parsed.nationalId?.isNotEmpty ?? false)) {
          scanResult = parsed;
        }
      }
    } catch (_) {
      debugPrint('OCR processing failed.');
    } finally {
      try {
        await recognizer?.close();
      } catch (_) {
        debugPrint('OCR recognizer cleanup failed.');
      }
      if (navigator.mounted && progress.isActive) {
        navigator.removeRoute(progress);
      }
    }

    if (!context.mounted) return null;
    if (scanResult == null) {
      _showScanFailure(context);
      return null;
    }

    ReviewService.instance.notifyOcrScanCompleted();
    PosthogService.instance.capture('ocr_scan_completed');
    return scanResult;
  }

  static void _showScanFailure(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.t('ocrScanFailed'))),
    );
  }

  static OcrScanResult parseOcrText({
    required String fullText,
    required List<String> lines,
    required bool isTurkish,
  }) {
    try {
      final mrzResult = _tryParseMrz(lines);
      if (mrzResult != null) {
        debugPrint('[OCR] Successfully parsed details from MRZ zone.');
        return mrzResult;
      }
    } catch (e) {
      debugPrint('[OCR] MRZ parsing error: $e');
    }

    String? parsedNationalId;
    final allNumbers = RegExp(r'\b\d{11}\b').allMatches(fullText).map((m) => m.group(0)!).toList();
    for (final num in allNumbers) {
      if (isValidTcNo(num)) {
        parsedNationalId = num;
        break;
      }
    }

    if (parsedNationalId == null) {
      final idKeywords = [
        'tc no',
        'tc kimlik',
        'kimlik no',
        'kimlik kartı no',
        'kimlik karti no',
        'kimlik numarası',
        'identity no',
        'identity number',
        'id no',
        'id number',
        'personal no',
        'personal number',
        'document no',
        'document number',
        'doc no',
        'belge no',
        'seri no',
        'serial no',
        'passport no',
        'passport number',
        'pass no',
        'no.'
      ];
      parsedNationalId = _extractValueForLabelRegex(lines, idKeywords);
      if (parsedNationalId != null) {
        parsedNationalId = parsedNationalId
            .replaceAll(RegExp(r'^[^A-Z0-9]+|[^A-Z0-9]+$'), '')
            .toUpperCase();
      }
    }

    if (parsedNationalId == null || parsedNationalId.length < 5) {
      final passportMatch = RegExp(r'\b[A-Z]{1,2}\d{7,9}\b', caseSensitive: false).firstMatch(fullText);
      if (passportMatch != null) {
        parsedNationalId = passportMatch.group(0)?.toUpperCase();
      }
    }

    final nationalId = (parsedNationalId?.length ?? 0) >= 5 ? parsedNationalId : null;

    String? phone;
    final phoneMatch = RegExp(r'\+?\d{1,4}[-.\s]?\d{3}[-.\s]?\d{3}[-.\s]?\d{4}').firstMatch(fullText);
    if (phoneMatch != null) {
      final matchedPhone = phoneMatch.group(0)!;
      final cleanPhone = matchedPhone.replaceAll(RegExp(r'\D'), '');
      final cleanNationalId = nationalId?.replaceAll(RegExp(r'\D'), '');

      if (cleanPhone != cleanNationalId && !(cleanPhone.length == 11 && !cleanPhone.startsWith('0'))) {
        phone = matchedPhone;
      }
    }

    String? email;
    final emailMatch = RegExp(r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b').firstMatch(fullText);
    if (emailMatch != null) {
      email = emailMatch.group(0);
    }

    String? extractedSurname;
    String? extractedGivenName;

    // 1. Search for Surname
    final surnameKeywords = ['soyad', 'surname', 'nachname', 'nom', 'apellido'];
    for (int i = 0; i < lines.length; i++) {
      final lineLower = lines[i].toLowerCase();
      bool hasSurname = false;
      String matchedKw = '';
      for (final kw in surnameKeywords) {
        if (lineLower.contains(kw)) {
          hasSurname = true;
          matchedKw = kw;
          break;
        }
      }

      if (hasSurname) {
        final idx = lineLower.indexOf(matchedKw);
        final rest = lines[i].substring(idx + matchedKw.length).trim();
        final cleanedSame = cleanNameCandidate(rest);
        if (cleanedSame != null && cleanedSame.length >= 2) {
          extractedSurname = cleanedSame;
          break;
        }

        for (int j = i + 1; j < min(i + 3, lines.length); j++) {
          final cleanedNext = cleanNameCandidate(lines[j]);
          if (cleanedNext != null && cleanedNext.length >= 2) {
            extractedSurname = cleanedNext;
            break;
          }
        }
        if (extractedSurname != null) break;
      }
    }

    // 2. Search for Given Name
    final givenNameKeywords = [
      'given names',
      'given name',
      'given',
      'adı',
      'adi',
      'vorname',
      'prenom',
      'prénom',
      'nombre'
    ]..sort((a, b) => b.length.compareTo(a.length));
    for (int i = 0; i < lines.length; i++) {
      final lineLower = lines[i].toLowerCase();

      // Skip if it contains surname keywords to prevent "soyadı" matching "adı"
      bool hasSurnameKw = false;
      for (final kw in surnameKeywords) {
        if (lineLower.contains(kw)) {
          hasSurnameKw = true;
          break;
        }
      }
      if (hasSurnameKw) continue;

      bool hasGivenName = false;
      String matchedKw = '';

      for (final kw in givenNameKeywords) {
        if (lineLower.contains(kw)) {
          hasGivenName = true;
          matchedKw = kw;
          break;
        }
      }

      if (!hasGivenName && lineLower.contains('name') && !lineLower.contains('surname') && !lineLower.contains('soyad')) {
        hasGivenName = true;
        matchedKw = 'name';
      }

      if (hasGivenName) {
        final idx = lineLower.indexOf(matchedKw);
        final rest = lines[i].substring(idx + matchedKw.length).trim();
        final cleanedSame = cleanNameCandidate(rest);
        if (cleanedSame != null && cleanedSame.length >= 2) {
          extractedGivenName = cleanedSame;
          break;
        }

        for (int j = i + 1; j < min(i + 3, lines.length); j++) {
          final cleanedNext = cleanNameCandidate(lines[j]);
          if (cleanedNext != null && cleanedNext.length >= 2) {
            extractedGivenName = cleanedNext;
            break;
          }
        }
        if (extractedGivenName != null) break;
      }
    }

    var name = '';
    if (extractedGivenName != null || extractedSurname != null) {
      if (extractedGivenName != null && extractedSurname != null) {
        name = '$extractedGivenName $extractedSurname';
      } else if (extractedGivenName != null) {
        name = extractedGivenName;
      } else {
        name = extractedSurname!;
      }
    } else {
      final nameCandidates = <String>[];
      for (final line in lines) {
        final cleaned = cleanNameCandidate(line);
        if (cleaned != null &&
            cleaned.length > 2 &&
            !cleaned.contains('TÜRKİYE') &&
            !cleaned.contains('CUMHURİYET') &&
            !cleaned.contains('KART') &&
            !cleaned.contains('IDENTITY') &&
            !cleaned.contains('REPUBLIC') &&
            !cleaned.contains('TURKEY') &&
            !cleaned.contains('CÜZDAN') &&
            !cleaned.contains('NÜFUS')) {
          nameCandidates.add(cleaned);
        }
      }
      if (nameCandidates.length >= 2) {
        name = '${nameCandidates[1]} ${nameCandidates[0]}';
      } else if (nameCandidates.isNotEmpty) {
        name = nameCandidates[0];
      }
    }

    final dateRegex = RegExp(r'\b(0[1-9]|[12]\d|3[01])[-./\s](0[1-9]|1[0-2])[-./\s](19\d\d|20\d\d)\b');
    DateTime? parseDateString(String dayStr, String monthStr, String yearStr) {
      try {
        final d = int.parse(dayStr);
        final m = int.parse(monthStr);
        final y = int.parse(yearStr);
        return DateTime(y, m, d);
      } catch (_) {
        return null;
      }
    }

    final birthKeywords = [
      'doğum',
      'dogum',
      'd.tarihi', 'd.tarih', 'd.tari', 'd. tar', 'd.t',
      'birth',
      'date of birth',
      'dob',
      'geburtsdatum',
      'geburt',
      'd.o.b',
      'naissance',
      'nacimiento',
      'fecha de nacimiento',
      'date de naissance'
    ];

    DateTime? parsedBirthDate;
    for (int i = 0; i < lines.length; i++) {
      final lineLower = lines[i].toLowerCase();
      final hasBirthKeyword = birthKeywords.any((kw) => lineLower.contains(kw));
      if (hasBirthKeyword) {
        for (int j = i; j < min(i + 3, lines.length); j++) {
          final match = dateRegex.firstMatch(lines[j]);
          if (match != null) {
            final day = match.group(1)!;
            final month = match.group(2)!;
            final year = match.group(3)!;
            final date = parseDateString(day, month, year);
            if (date != null) {
              parsedBirthDate = date;
              break;
            }
          }
        }
      }
      if (parsedBirthDate != null) break;
    }

    if (parsedBirthDate == null) {
      final List<DateTime> allDates = [];
      for (final line in lines) {
        final matches = dateRegex.allMatches(line);
        for (final match in matches) {
          final day = match.group(1)!;
          final month = match.group(2)!;
          final year = match.group(3)!;
          final date = parseDateString(day, month, year);
          if (date != null) {
            allDates.add(date);
          }
        }
      }
      if (allDates.isNotEmpty) {
        allDates.sort((a, b) => a.compareTo(b));
        parsedBirthDate = allDates.first;
      }
    }


    final genderKeywords = [
      'cinsiyet',
      'cinsiyeti',
      'sex',
      'gender',
      'geschlecht',
      'genre',
      'género',
      'genero'
    ];

    String? parsedGender;
    for (int i = 0; i < lines.length; i++) {
      final lineLower = lines[i].toLowerCase();
      final hasGenderKeyword = genderKeywords.any((kw) => lineLower.contains(kw));
      if (hasGenderKeyword) {
        for (int j = i; j < min(i + 2, lines.length); j++) {
          final tokens = lines[j].toUpperCase().split(RegExp(r'[^A-ZÇĞİÖŞÜ]'));
          for (final token in tokens) {
            if (token == 'E' ||
                token == 'M' ||
                token == 'ERKEK' ||
                token == 'MALE' ||
                token == 'MÄNNLICH' ||
                token == 'HOMME' ||
                token == 'MASCULINO') {
              parsedGender = 'male';
              break;
            }
            if (token == 'K' ||
                token == 'F' ||
                token == 'W' ||
                token == 'KADIN' ||
                token == 'FEMALE' ||
                token == 'WEIBLICH' ||
                token == 'FEMME' ||
                token == 'FEMENINO') {
              parsedGender = 'female';
              break;
            }
          }
          if (parsedGender != null) break;
        }
      }
      if (parsedGender != null) break;
    }

    if (parsedGender == null) {
      final fullTextUpper = fullText.toUpperCase();
      if (fullTextUpper.contains('ERKEK') ||
          RegExp(r'\bMALE\b').hasMatch(fullTextUpper) ||
          fullTextUpper.contains('MASCULINO') ||
          fullTextUpper.contains('HOMME')) {
        parsedGender = 'male';
      } else if (fullTextUpper.contains('KADIN') ||
          fullTextUpper.contains('FEMALE') ||
          fullTextUpper.contains('FEMENINO') ||
          fullTextUpper.contains('FEMME')) {
        parsedGender = 'female';
      }
    }

    return OcrScanResult(
      name: name,
      phone: phone,
      nationalId: nationalId,
      email: email,
      birthDate: parsedBirthDate,
      gender: parsedGender,
    );
  }

  static String? _extractValueForLabelRegex(List<String> lines, List<String> keywords) {
    final sortedKeywords = List<String>.from(keywords)..sort((a, b) => b.length.compareTo(a.length));

    for (int i = 0; i < lines.length; i++) {
      final lineText = lines[i];
      final lineLower = lineText.toLowerCase();

      String? matchedKeyword;
      int matchedIdx = -1;
      for (final kw in sortedKeywords) {
        final idx = lineLower.indexOf(kw);
        if (idx != -1) {
          bool beforeIsLetter = false;
          if (idx > 0) {
            beforeIsLetter = RegExp(r'^\p{L}$', unicode: true).hasMatch(lineLower[idx - 1]);
          }
          bool afterIsLetter = false;
          if (idx + kw.length < lineLower.length) {
            afterIsLetter = RegExp(r'^\p{L}$', unicode: true).hasMatch(lineLower[idx + kw.length]);
          }

          if (!beforeIsLetter && !afterIsLetter) {
            matchedKeyword = kw;
            matchedIdx = idx;
            break;
          }
        }
      }

      if (matchedKeyword != null && matchedIdx != -1) {
        String restOfLine = lineText.substring(matchedIdx + matchedKeyword.length);
        restOfLine = restOfLine.replaceFirst(RegExp(r'^[\s/\\:;\-_=]+'), '').trim();

        if (restOfLine.length > 1 && !_isCommonNoise(restOfLine) && !restOfLine.contains('<')) {
          return restOfLine;
        }

        for (int j = i + 1; j < min(i + 3, lines.length); j++) {
          final candidate = lines[j].trim();
          if (candidate.isNotEmpty &&
              !candidate.contains('/') &&
              !candidate.contains('<') &&
              !_isCommonNoise(candidate)) {
            return candidate;
          }
        }
      }
    }
    return null;
  }

  static OcrScanResult? _tryParseMrz(List<String> lines) {
    final cleanLines = lines
        .map((l) => l.replaceAll(RegExp(r'\s+'), '').toUpperCase())
        .where((l) => l.contains('<') && (l.length == 30 || l.length == 44))
        .toList();

    if (cleanLines.length >= 3) {
      for (int i = 0; i <= cleanLines.length - 3; i++) {
        final l1 = cleanLines[i];
        final l2 = cleanLines[i + 1];
        final l3 = cleanLines[i + 2];

        if (l1.length == 30 && l2.length == 30 && l3.length == 30) {
          final isL1Valid = l1.startsWith(RegExp(r'[IAC]'));
          final isL2Valid = RegExp(r'^\d{6}').hasMatch(l2);

          if (isL1Valid && isL2Valid) {
            try {
              String docNo = l1.substring(5, 14).replaceAll('<', '').trim();
              final birthStr = l2.substring(0, 6);
              final birthDate = _parseMrzDate(birthStr);
              final sexChar = l2[7];
              final gender = sexChar == 'M' ? 'male' : (sexChar == 'F' ? 'female' : null);

              final nameParts = l3.split('<<');
              String surname = '';
              String givenNames = '';
              if (nameParts.isNotEmpty) {
                surname = nameParts[0].replaceAll('<', ' ').trim();
              }
              if (nameParts.length > 1) {
                givenNames = nameParts[1].replaceAll('<', ' ').trim();
              }
              final name = givenNames.isNotEmpty ? '$givenNames $surname' : surname;

              return OcrScanResult(
                name: name,
                nationalId: docNo.isEmpty ? null : docNo,
                birthDate: birthDate,
                gender: gender,
              );
            } catch (e) {
              debugPrint('[OCR] Failed to parse TD1 MRZ: $e');
            }
          }
        }
      }
    }

    if (cleanLines.length >= 2) {
      for (int i = 0; i <= cleanLines.length - 2; i++) {
        final l1 = cleanLines[i];
        final l2 = cleanLines[i + 1];

        if (l1.length == 44 && l2.length == 44) {
          final isL1Valid = l1.startsWith('P');
          final isL2Valid = RegExp(r'^[A-Z0-9<]{9}\d[A-Z]{3}\d{6}').hasMatch(l2);

          if (isL1Valid && isL2Valid) {
            try {
              String docNo = l2.substring(0, 9).replaceAll('<', '').trim();
              final birthStr = l2.substring(13, 19);
              final birthDate = _parseMrzDate(birthStr);
              final sexChar = l2[20];
              final gender = sexChar == 'M' ? 'male' : (sexChar == 'F' ? 'female' : null);

              final nameSection = l1.substring(5);
              final nameParts = nameSection.split('<<');
              String surname = '';
              String givenNames = '';
              if (nameParts.isNotEmpty) {
                surname = nameParts[0].replaceAll('<', ' ').trim();
              }
              if (nameParts.length > 1) {
                givenNames = nameParts[1].replaceAll('<', ' ').trim();
              }
              final name = givenNames.isNotEmpty ? '$givenNames $surname' : surname;

              return OcrScanResult(
                name: name,
                nationalId: docNo.isEmpty ? null : docNo,
                birthDate: birthDate,
                gender: gender,
              );
            } catch (e) {
              debugPrint('[OCR] Failed to parse TD3 MRZ: $e');
            }
          }
        }
      }
    }

    return null;
  }

  static DateTime? _parseMrzDate(String dateStr) {
    try {
      final yy = int.parse(dateStr.substring(0, 2));
      final mm = int.parse(dateStr.substring(2, 4));
      final dd = int.parse(dateStr.substring(4, 6));

      final now = DateTime.now();
      final currentYearLastTwo = now.year % 100;
      final century = (yy <= currentYearLastTwo) ? 2000 : 1900;
      return DateTime(century + yy, mm, dd);
    } catch (_) {
      return null;
    }
  }
}
