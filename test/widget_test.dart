import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rfid_cloner_app/main.dart';
import 'package:rfid_cloner_app/models/gate_verification_model.dart';
import 'package:rfid_cloner_app/models/rfid_tag_model.dart';
import 'package:rfid_cloner_app/services/tag_storage_service.dart';
import 'package:rfid_cloner_app/utils/hex_utils.dart';
import 'package:rfid_cloner_app/utils/rfid_classifier.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await TagStorageService.init();
  });

  group('RFID Cloner App UI Tests', () {
    testWidgets('App renders navigation and default scanner tab', (WidgetTester tester) async {
      await tester.pumpWidget(const RfidClonerApp());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verify AppBar
      expect(find.text('RFID / NFC SCANNER'), findsOneWidget);

      // Verify Navigation Destinations
      expect(find.text('Scan'), findsOneWidget);
      expect(find.text('Clone'), findsOneWidget);
      expect(find.text('Gate Test'), findsOneWidget);
      expect(find.text('Write'), findsOneWidget);
      expect(find.text('Library'), findsOneWidget);
      expect(find.text('Diagnostics'), findsOneWidget);

      // Verify Scanner UI elements
      expect(find.text('START SCAN'), findsOneWidget);
      expect(find.text('Simulate Tag Scan (Test Mode)'), findsOneWidget);
    });

    testWidgets('Navigation switches between tabs smoothly including Gate Test', (WidgetTester tester) async {
      await tester.pumpWidget(const RfidClonerApp());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Tap on Gate Test tab
      await tester.tap(find.text('Gate Test'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('AUTOGATE SIMULATOR'), findsOneWidget);
      expect(find.text('TERMINAL GATE #01'), findsOneWidget);

      // Tap on Diagnostics tab
      await tester.tap(find.text('Diagnostics'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('DIAGNOSTICS & GUIDE'), findsOneWidget);
      expect(find.text('HARDWARE AUDIT'), findsOneWidget);

      // Tap on Write tab
      await tester.tap(find.text('Write'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('WRITE CUSTOM TAG'), findsOneWidget);

      // Tap on Library tab
      await tester.tap(find.text('Library'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('TAG LIBRARY'), findsOneWidget);
    });
  });

  group('GateVerifier Logic Tests', () {
    final masterEktp = RfidTagModel(
      id: '0E:47:4B:02:45:C6:5F',
      rawUid: '0E474B0245C65F',
      name: 'Original e-KTP Access',
      scannedAt: DateTime(2026, 1, 1),
      cardType: 'ISO-DEP (MIFARE DESFire / e-KTP)',
      standard: 'ISO/IEC 14443-4',
      frequency: '13.56 MHz (HF)',
      technologies: const ['android.nfc.tech.IsoDep', 'android.nfc.tech.NfcA'],
      memorySize: 8192,
      isWritable: false,
    );

    final identicalClone = RfidTagModel(
      id: '0E:47:4B:02:45:C6:5F',
      rawUid: '0E474B0245C65F',
      name: '7-Byte Magic CUID Clone',
      scannedAt: DateTime(2026, 1, 1),
      cardType: 'ISO-DEP (MIFARE DESFire / e-KTP)',
      standard: 'ISO/IEC 14443-4',
      frequency: '13.56 MHz (HF)',
      technologies: const ['android.nfc.tech.IsoDep', 'android.nfc.tech.NfcA'],
      memorySize: 8192,
      isWritable: true,
    );

    final wrongCard4Byte = RfidTagModel(
      id: '53:8D:1C:2B',
      rawUid: '538D1C2B',
      name: 'Ordinary 4-Byte MIFARE Card',
      scannedAt: DateTime(2026, 1, 1),
      cardType: 'MIFARE Classic 1K',
      standard: 'ISO/IEC 14443-3 Type A',
      frequency: '13.56 MHz (HF)',
      technologies: const ['android.nfc.tech.NfcA', 'android.nfc.tech.MifareClassic'],
      memorySize: 1024,
      isWritable: true,
    );

    test('Grants access when cloned card UID matches enrolled master card', () {
      final result = GateVerifier.evaluate(
        masterTag: masterEktp,
        testTag: identicalClone,
        mode: GateMatchMode.uidOnly,
      );

      expect(result.isGranted, isTrue);
      expect(result.statusTitle, 'ACCESS GRANTED');
      expect(result.diffDetails.any((d) => d.contains('✓ UID Identical')), isTrue);
      expect(result.confidencePercent, 98);
      expect(result.reliability, GateReliabilityLevel.high);
      expect(result.securityThreatAssessment, contains('Kategori 1'));
    });

    test('Identifies moderate confidence for MIFARE Classic without decrypted sector keys', () {
      final result = GateVerifier.evaluate(
        masterTag: wrongCard4Byte,
        testTag: wrongCard4Byte,
        mode: GateMatchMode.uidOnly,
      );

      expect(result.isGranted, isTrue);
      expect(result.confidencePercent, 50);
      expect(result.reliability, GateReliabilityLevel.moderate);
      expect(result.securityThreatAssessment, contains('Kategori 2'));
      expect(result.hardwareRecommendation, contains('Proxmark3'));
    });

    test('Denies access and identifies UID length mismatch when using 4-byte card against 7-byte master', () {
      final result = GateVerifier.evaluate(
        masterTag: masterEktp,
        testTag: wrongCard4Byte,
        mode: GateMatchMode.uidOnly,
      );

      expect(result.isGranted, isFalse);
      expect(result.statusTitle, 'ACCESS DENIED');
      expect(result.reason, contains('UID does not match'));
      expect(result.diffDetails.any((d) => d.contains('UID Length Mismatch')), isTrue);
    });

    test('Denies access when technology protocols mismatch in strict mode', () {
      // Card with matching UID but incompatible protocol
      final fakeCloneWrongProtocol = RfidTagModel(
        id: '0E:47:4B:02:45:C6:5F',
        rawUid: '0E474B0245C65F',
        name: 'UID match but wrong protocol',
        scannedAt: DateTime(2026, 1, 1),
        cardType: 'NFC-V Vicinity Tag',
        standard: 'ISO/IEC 15693',
        frequency: '13.56 MHz',
        technologies: const ['android.nfc.tech.NfcV'],
        memorySize: 512,
      );

      final result = GateVerifier.evaluate(
        masterTag: masterEktp,
        testTag: fakeCloneWrongProtocol,
        mode: GateMatchMode.uidAndTech,
      );

      expect(result.isGranted, isFalse);
      expect(result.statusTitle, 'ACCESS DENIED');
      expect(result.reason, contains('Technology mismatch'));
      expect(result.diffDetails.any((d) => d.contains('Tech Mismatch')), isTrue);
    });
  });

  group('HexUtils Unit Tests', () {
    test('Converts byte list to formatted hex', () {
      final bytes = [0x04, 0xA2, 0x3B, 0x5C];
      expect(HexUtils.formatBytes(bytes), '04:A2:3B:5C');
      expect(HexUtils.bytesToHex(bytes), '04A23B5C');
    });

    test('Parses hex string to bytes', () {
      final parsed = HexUtils.hexToBytes('04A23B5C');
      expect(parsed, Uint8List.fromList([0x04, 0xA2, 0x3B, 0x5C]));
    });

    test('Converts bytes to ASCII representation', () {
      final asciiBytes = [0x48, 0x65, 0x6C, 0x6C, 0x6F]; // 'Hello'
      expect(HexUtils.bytesToAscii(asciiBytes), 'Hello');
    });
  });

  group('RfidClassifier Unit Tests', () {
    test('Correctly identifies MIFARE Classic 1K', () {
      final result = RfidClassifier.classify(
        techList: ['android.nfc.tech.NfcA', 'android.nfc.tech.MifareClassic'],
        memorySize: 1024,
      );
      expect(result.cardType, 'MIFARE Classic 1K');
      expect(result.cloneable, isTrue);
    });

    test('Correctly identifies NTAG215 Amiibo tag', () {
      final result = RfidClassifier.classify(
        techList: ['android.nfc.tech.NfcA', 'android.nfc.tech.MifareUltralight'],
        memorySize: 504,
      );
      expect(result.cardType, contains('NTAG215'));
    });
  });
}
