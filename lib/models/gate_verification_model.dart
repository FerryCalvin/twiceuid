import 'rfid_tag_model.dart';

/// Verification strictness levels for the simulated autogate.
enum GateMatchMode {
  /// Standard commercial access gates (apartment, office, turnstile) that only check the UID.
  uidOnly,

  /// Validates both the UID and the physical NFC standard / technology list.
  uidAndTech,

  /// Strict security gate validating UID, technology, and sector/NDEF payload.
  fullData,
}

/// Real-world simulation reliability score based on card encryption architecture.
enum GateReliabilityLevel {
  /// High reliability (e.g. e-KTP / ISO-DEP UID gates or fully readable NDEF tags).
  high,

  /// Moderate reliability (MIFARE Classic where sectors may be encrypted with secret reader keys).
  moderate,

  /// Low reliability (Proprietary encrypted smartcard where reader performs crypto handshake).
  low,
}

/// Record of an access attempt on the autogate simulator.
class GateAccessAttempt {
  final DateTime timestamp;
  final String scannedUid;
  final String rawScannedUid;
  final String cardType;
  final bool isGranted;
  final String statusTitle;
  final String reason;
  final List<String> diffDetails;
  final RfidTagModel scannedTag;

  // Real-world gate intelligence fields
  final GateReliabilityLevel reliability;
  final int confidencePercent;
  final String securityThreatAssessment;
  final String hardwareRecommendation;

  const GateAccessAttempt({
    required this.timestamp,
    required this.scannedUid,
    required this.rawScannedUid,
    required this.cardType,
    required this.isGranted,
    required this.statusTitle,
    required this.reason,
    required this.diffDetails,
    required this.scannedTag,
    required this.reliability,
    required this.confidencePercent,
    required this.securityThreatAssessment,
    required this.hardwareRecommendation,
  });
}

/// Helper to compare a test card against a master/enrolled card under the given match mode.
class GateVerifier {
  static GateAccessAttempt evaluate({
    required RfidTagModel masterTag,
    required RfidTagModel testTag,
    required GateMatchMode mode,
  }) {
    final now = DateTime.now();
    final masterClean = masterTag.rawUid.toUpperCase().replaceAll(':', '').replaceAll(' ', '');
    final testClean = testTag.rawUid.toUpperCase().replaceAll(':', '').replaceAll(' ', '');

    final List<String> diffs = [];
    bool isGranted = true;
    String statusTitle = 'ACCESS GRANTED';
    String reason = 'Card verified successfully.';

    // 1. Check UID Match
    final bool uidMatches = (masterClean == testClean);
    if (!uidMatches) {
      isGranted = false;
      statusTitle = 'ACCESS DENIED';
      reason = 'UID does not match enrolled master card.';

      final masterByteLen = masterClean.length ~/ 2;
      final testByteLen = testClean.length ~/ 2;

      diffs.add('Target Master UID : ${masterTag.id} ($masterByteLen Bytes)');
      diffs.add('Scanned Test UID  : ${testTag.id} ($testByteLen Bytes)');

      if (masterByteLen != testByteLen) {
        diffs.add('⚠️ UID Length Mismatch: Master is $masterByteLen-byte, but test card is $testByteLen-byte.');
      } else {
        diffs.add('⚠️ UID Value Mismatch: Hex values do not match.');
      }
    } else {
      diffs.add('✓ UID Identical: ${testTag.id} (${testClean.length ~/ 2} Bytes)');
    }

    // 2. Check Technology / Protocol Match (if mode is uidAndTech or fullData)
    if (mode == GateMatchMode.uidAndTech || mode == GateMatchMode.fullData) {
      final masterTechs = masterTag.technologies.map((t) => t.split('.').last).toSet();
      final testTechs = testTag.technologies.map((t) => t.split('.').last).toSet();
      final commonTechs = masterTechs.intersection(testTechs);

      if (commonTechs.isEmpty) {
        if (isGranted) {
          isGranted = false;
          statusTitle = 'ACCESS DENIED';
          reason = 'Technology mismatch. Target protocol not supported by test card.';
        }
        diffs.add('⚠️ Tech Mismatch: Expected [${masterTechs.join(', ')}], got [${testTechs.join(', ')}]');
      } else {
        diffs.add('✓ Tech Protocol Compatible: [${commonTechs.join(', ')}]');
      }
    }

    // 3. Check Payload / Sector Data (if mode is fullData)
    if (mode == GateMatchMode.fullData) {
      if (masterTag.ndefRecords.isNotEmpty) {
        if (testTag.ndefRecords.isEmpty) {
          if (isGranted) {
            isGranted = false;
            statusTitle = 'ACCESS DENIED';
            reason = 'NDEF Data missing on test card.';
          }
          diffs.add('⚠️ Missing NDEF: Master has ${masterTag.ndefRecords.length} records.');
        } else {
          diffs.add('✓ NDEF Payload Present: ${testTag.ndefRecords.length} records.');
        }
      }

      if (masterTag.sectorData.isNotEmpty) {
        int matchingSectors = 0;
        masterTag.sectorData.forEach((sector, data) {
          if (testTag.sectorData[sector] == data) {
            matchingSectors++;
          }
        });
        if (matchingSectors < masterTag.sectorData.length) {
          if (isGranted) {
            isGranted = false;
            statusTitle = 'ACCESS DENIED';
            reason = 'Sector memory mismatch ($matchingSectors/${masterTag.sectorData.length} matched).';
          }
          diffs.add('⚠️ Sector Mismatch: Only $matchingSectors of ${masterTag.sectorData.length} sectors match.');
        } else {
          diffs.add('✓ All $matchingSectors sectors match master data.');
        }
      }
    }

    // 4. Calculate Real-World Threat Assessment & Reliability Score
    GateReliabilityLevel reliability;
    int confidencePercent;
    String securityAssessment;
    String hardwareRecommendation;

    final isIsoDep = masterTag.technologies.any((t) => t.toLowerCase().contains('isodep'));
    final isMifare = masterTag.technologies.any((t) => t.toLowerCase().contains('mifareclassic'));

    if (isIsoDep) {
      // Case A: e-KTP / ISO-DEP (SAM Dukcapil is impossible for commercial gates to hold)
      reliability = GateReliabilityLevel.high;
      confidencePercent = 98;
      securityAssessment = 'Sistem Gerbang Kategori 1 (UID-Only). e-KTP menggunakan enkripsi SAM Dukcapil yang tidak dimiliki reader swasta. Karena itu, gerbang 100% dipastikan hanya memeriksa nomor UID 7-Byte.';
      hardwareRecommendation = 'Gunakan kartu CUID 7-Byte yang valid. Kartu hasil salinan dijamin tembus di gerbang fisik.';
    } else if (isMifare) {
      if (masterTag.sectorData.isEmpty) {
        // Case B: MIFARE Classic with custom secret keys
        reliability = GateReliabilityLevel.moderate;
        confidencePercent = 50;
        securityAssessment = 'Potensi Gerbang Kategori 2 (Sector-Encrypted). Kartu asli memiliki sektor yang terkunci Key A/B non-default. Jika gerbang memeriksa data blok terenkripsi, HP dapat menghasilkan False Positive (Aplikasi menyatakan Lolos, namun Gerbang Fisik Menolak).';
        hardwareRecommendation = 'Gunakan Proxmark3 dengan perintah `hf mf sniff` atau `hf mf nested` untuk menduplikasi seluruh sektor data kriptografis kartu.';
      } else {
        reliability = GateReliabilityLevel.high;
        confidencePercent = 85;
        securityAssessment = 'Sebagian sektor kartu asli terbaca menggunakan kunci standar pabrik.';
        hardwareRecommendation = 'Pastikan data sektor di-clone ke kartu magic CUID.';
      }
    } else {
      // Case C: NTAG / NFC Forum Type 2
      reliability = GateReliabilityLevel.high;
      confidencePercent = 92;
      securityAssessment = 'Protokol NFC Forum standar. Umumnya menggunakan pembacaan UID dan payload NDEF terbuka.';
      hardwareRecommendation = 'Kartu target biasa atau NTAG21x kompatibel untuk duplikasi.';
    }

    return GateAccessAttempt(
      timestamp: now,
      scannedUid: testTag.id,
      rawScannedUid: testTag.rawUid,
      cardType: testTag.cardType,
      isGranted: isGranted,
      statusTitle: statusTitle,
      reason: reason,
      diffDetails: diffs,
      scannedTag: testTag,
      reliability: reliability,
      confidencePercent: confidencePercent,
      securityThreatAssessment: securityAssessment,
      hardwareRecommendation: hardwareRecommendation,
    );
  }
}
