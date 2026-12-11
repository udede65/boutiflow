import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/core/localization/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:roompilot_flutter/core/services/ocr_scanner_service.dart';

void main() {
  testWidgets('ML Kit failure returns no result and closes the progress dialog',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'ocr_processing_consent_granted': true,
    });
    const picker = MethodChannel('plugins.flutter.io/image_picker');
    const recognizer = MethodChannel('google_mlkit_text_recognizer');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(picker, (_) async => '/tmp/test-id.jpg');
    var closed = false;
    messenger.setMockMethodCallHandler(recognizer, (call) async {
      if (call.method == 'vision#startTextRecognizer') {
        throw PlatformException(code: 'recognition_failed');
      }
      expect(call.method, 'vision#closeTextRecognizer');
      closed = true;
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(picker, null);
      messenger.setMockMethodCallHandler(recognizer, null);
    });

    OcrScanResult? result;
    var completed = false;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [AppLocalizationsDelegate()],
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await OcrScannerService.scanIdCard(context);
              completed = true;
            },
            child: const Text('Scan'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Scan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose from Gallery'));
    await tester.pumpAndSettle();

    expect(completed, isTrue);
    expect(closed, isTrue);
    expect(result, isNull);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.textContaining('Could not scan the document'), findsOneWidget);
  });

  group('OcrScannerService.parseOcrText Tests', () {
    test('missing fields stay empty instead of inventing identity data', () {
      for (final isTurkish in [true, false]) {
        final empty = OcrScannerService.parseOcrText(
          fullText: '',
          lines: const [],
          isTurkish: isTurkish,
        );
        expect(empty.name, isEmpty);
        expect(empty.nationalId, isNull);
        expect(empty.birthDate, isNull);
        expect(empty.gender, isNull);

        final partial = OcrScannerService.parseOcrText(
          fullText: 'Document No: A12B34567',
          lines: const ['Document No: A12B34567'],
          isTurkish: isTurkish,
        );
        expect(partial.nationalId, 'A12B34567');
        expect(partial.name, isEmpty);
        expect(partial.birthDate, isNull);
        expect(partial.gender, isNull);

        final invalidNumber = OcrScannerService.parseOcrText(
          fullText: 'T.C. No: 12345678901',
          lines: const ['T.C. No: 12345678901'],
          isTurkish: isTurkish,
        );
        expect(invalidNumber.nationalId, isNull);
      }
    });

    test('Successfully parses Turkish ID with Cinsiyeti, Doğum Tarihi and TC',
        () {
      const fullText = '''
TÜRKİYE CUMHURİYETİ KİMLİK KARTI
T.C. No: 12345678950
Soyadı / Surname: YILMAZ
Adı / Given Name: AHMET CAN
Doğum Tarihi / Date of Birth: 15.05.1990
Cinsiyeti / Sex: E
Son Geçerlilik: 15.05.2030
''';
      final lines = [
        'TÜRKİYE CUMHURİYETİ KİMLİK KARTI',
        'T.C. No: 12345678950',
        'Soyadı / Surname: YILMAZ',
        'Adı / Given Name: AHMET CAN',
        'Doğum Tarihi / Date of Birth: 15.05.1990',
        'Cinsiyeti / Sex: E',
        'Son Geçerlilik: 15.05.2030'
      ];

      final result = OcrScannerService.parseOcrText(
        fullText: fullText,
        lines: lines,
        isTurkish: true,
      );

      expect(result.name, 'AHMET CAN YILMAZ');
      expect(result.nationalId, '12345678950');
      expect(result.birthDate, DateTime(1990, 5, 15));
      expect(result.gender, 'male');
    });

    test('Successfully parses English ID details with custom document number',
        () {
      const fullText = '''
REPUBLIC OF TURKEY IDENTITY CARD
Document No: A12B34567
Surname: SMITH
Given Names: JANE
Date of Birth: 24-08-1988
Sex: F
Expiry Date: 24-08-2028
''';
      final lines = [
        'REPUBLIC OF TURKEY IDENTITY CARD',
        'Document No: A12B34567',
        'Surname: SMITH',
        'Given Names: JANE',
        'Date of Birth: 24-08-1988',
        'Sex: F',
        'Expiry Date: 24-08-2028'
      ];

      final result = OcrScannerService.parseOcrText(
        fullText: fullText,
        lines: lines,
        isTurkish: false,
      );

      expect(result.name, 'JANE SMITH');
      expect(result.nationalId, 'A12B34567');
      expect(result.birthDate, DateTime(1988, 8, 24));
      expect(result.gender, 'female');
    });

    test('Falls back to earliest date when birth date keyword is missing', () {
      const fullText = '''
CARD DETAILS
15.12.2025
01.01.1975
15.12.2035
''';
      final lines = [
        'CARD DETAILS',
        '15.12.2025',
        '01.01.1975',
        '15.12.2035',
      ];

      final result = OcrScannerService.parseOcrText(
        fullText: fullText,
        lines: lines,
        isTurkish: true,
      );

      // Should pick 1975 since it is the earliest date
      expect(result.birthDate, DateTime(1975, 1, 1));
    });

    test(
        'Falls back to gender matching when explicit gender word is in fullText',
        () {
      const fullText = '''
USER INFORMATION
GENDER IS MALE
NAME: JOHN
''';
      final lines = [
        'USER INFORMATION',
        'GENDER IS MALE',
        'NAME: JOHN',
      ];

      final result = OcrScannerService.parseOcrText(
        fullText: fullText,
        lines: lines,
        isTurkish: false,
      );

      expect(result.gender, 'male');
    });

    test('Parses passport/general document number from fallback regex', () {
      const fullText = '''
PASSPORT OF GERMANY
NO. UZ8912345
NAME: SCHMIDT
''';
      final lines = [
        'PASSPORT OF GERMANY',
        'NO. UZ8912345',
        'NAME: SCHMIDT',
      ];

      final result = OcrScannerService.parseOcrText(
        fullText: fullText,
        lines: lines,
        isTurkish: false,
      );

      expect(result.nationalId, 'UZ8912345');
    });

    test(
        'Strips noisy OCR artifacts like (S) and single-letter junk from names',
        () {
      expect(OcrScannerService.cleanNameCandidate('SOYADI / SURNAME (S) DEDE'),
          'DEDE');
      expect(OcrScannerService.cleanNameCandidate('ADI / GIVEN NAME FERHAT'),
          'FERHAT');

      const fullText = '''
TÜRKİYE CUMHURİYETİ KİMLİK KARTI
T.C. No: 12345678901
Soyadı / Surname: (S) DEDE
Adı / Given Name: FERHAT
Doğum Tarihi: 10.10.1995
Cinsiyeti: E
''';
      final lines = [
        'TÜRKİYE CUMHURİYETİ KİMLİK KARTI',
        'T.C. No: 12345678901',
        'Soyadı / Surname: (S) DEDE',
        'Adı / Given Name: FERHAT',
        'Doğum Tarihi: 10.10.1995',
        'Cinsiyeti: E',
      ];

      final result = OcrScannerService.parseOcrText(
        fullText: fullText,
        lines: lines,
        isTurkish: true,
      );

      expect(result.name, 'FERHAT DEDE');
    });
  });
}
