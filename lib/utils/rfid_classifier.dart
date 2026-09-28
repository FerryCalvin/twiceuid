/// Helper to classify RFID / NFC card types and specifications.
class RfidClassifier {
  /// Identifies the card family and standard based on tech list and properties.
  static CardClassification classify({
    required List<String> techList,
    int? memorySize,
    int? sak,
    int? atqa,
  }) {
    final lowerTechs = techList.map((t) => t.toLowerCase()).toList();

    // MIFARE Classic detection
    if (lowerTechs.any((t) => t.contains('mifareclassic'))) {
      if (memorySize == 4096) {
        return const CardClassification(
          cardType: 'MIFARE Classic 4K',
          standard: 'ISO/IEC 14443-3 Type A',
          frequency: '13.56 MHz (HF)',
          description: 'NXP MIFARE Classic 4K (4096 Bytes, 40 Sectors). Commonly used in transit and older access badges.',
          cloneable: true,
          requiresMagicUid: true,
        );
      }
      return const CardClassification(
        cardType: 'MIFARE Classic 1K',
        standard: 'ISO/IEC 14443-3 Type A',
        frequency: '13.56 MHz (HF)',
        description: 'NXP MIFARE Classic 1K (1024 Bytes, 16 Sectors). Most popular smart card for access control, hotel keys & lockers.',
        cloneable: true,
        requiresMagicUid: true,
      );
    }

    // MIFARE Ultralight / NTAG series detection
    if (lowerTechs.any((t) => t.contains('mifareultralight'))) {
      if (memorySize != null) {
        if (memorySize >= 888) {
          return const CardClassification(
            cardType: 'NXP NTAG216',
            standard: 'ISO/IEC 14443-3 Type A / NFC Forum Type 2',
            frequency: '13.56 MHz (HF)',
            description: 'High capacity NTAG216 (888 Bytes user memory). Used for business cards and large data payloads.',
            cloneable: true,
            requiresMagicUid: false,
          );
        } else if (memorySize >= 504) {
          return const CardClassification(
            cardType: 'NXP NTAG215 (Amiibo Compatible)',
            standard: 'ISO/IEC 14443-3 Type A / NFC Forum Type 2',
            frequency: '13.56 MHz (HF)',
            description: 'NTAG215 (504 Bytes). Standard tag used for Nintendo Amiibo backups, gaming tokens, and smart posters.',
            cloneable: true,
            requiresMagicUid: false,
          );
        } else if (memorySize >= 144) {
          return const CardClassification(
            cardType: 'NXP NTAG213',
            standard: 'ISO/IEC 14443-3 Type A / NFC Forum Type 2',
            frequency: '13.56 MHz (HF)',
            description: 'NTAG213 (144 Bytes user memory). High performance, cost-effective NFC sticker standard.',
            cloneable: true,
            requiresMagicUid: false,
          );
        }
      }
      return const CardClassification(
        cardType: 'MIFARE Ultralight / NTAG Series',
        standard: 'ISO/IEC 14443-3 Type A / NFC Forum Type 2',
        frequency: '13.56 MHz (HF)',
        description: 'NXP MIFARE Ultralight or NTAG tag. Supports NDEF messaging and OTP memory blocks.',
        cloneable: true,
        requiresMagicUid: false,
      );
    }

    // ISO-DEP / DESFire / SmartMX
    if (lowerTechs.any((t) => t.contains('isodep'))) {
      return const CardClassification(
        cardType: 'ISO-DEP (MIFARE DESFire / EMV / ePassport)',
        standard: 'ISO/IEC 14443-4',
        frequency: '13.56 MHz (HF)',
        description: 'High security cryptographic card (e.g. MIFARE DESFire EV1/EV2/EV3, Bank Card, or Biometric Passport). Read-only UID clone without cryptographic keys.',
        cloneable: false,
        requiresMagicUid: true,
      );
    }

    // NFC-V (ISO 15693) Vicinity Tag
    if (lowerTechs.any((t) => t.contains('nfcv'))) {
      return const CardClassification(
        cardType: 'NFC-V (Vicinity Tag / ICODE)',
        standard: 'ISO/IEC 15693',
        frequency: '13.56 MHz (HF Vicinity)',
        description: 'Long-range vicinity RFID card (up to 1.5m with industrial reader). Common in library books, ski passes & asset tracking.',
        cloneable: true,
        requiresMagicUid: false,
      );
    }

    // NFC-F (JIS X 6319-4 / FeliCa)
    if (lowerTechs.any((t) => t.contains('nfcf'))) {
      return const CardClassification(
        cardType: 'Sony FeliCa',
        standard: 'JIS X 6319-4 / ISO/IEC 18092',
        frequency: '13.56 MHz (HF)',
        description: 'High speed contactless card standard popular in Japan and Asia (Suica, Pasmo, Octopus transit cards).',
        cloneable: false,
        requiresMagicUid: true,
      );
    }

    // Generic NFC-A Tag
    if (lowerTechs.any((t) => t.contains('nfca'))) {
      return const CardClassification(
        cardType: 'ISO 14443 Type A Tag',
        standard: 'ISO/IEC 14443-3 Type A',
        frequency: '13.56 MHz (HF)',
        description: 'Standard 13.56 MHz Type-A High Frequency Contactless Smart Tag.',
        cloneable: true,
        requiresMagicUid: false,
      );
    }

    // Generic NFC-B Tag
    if (lowerTechs.any((t) => t.contains('nfcb'))) {
      return const CardClassification(
        cardType: 'ISO 14443 Type B Tag',
        standard: 'ISO/IEC 14443-3 Type B',
        frequency: '13.56 MHz (HF)',
        description: 'Type-B High Frequency Tag commonly used in government IDs and secure tokens.',
        cloneable: false,
        requiresMagicUid: false,
      );
    }

    return const CardClassification(
      cardType: 'Standard NFC / RFID Tag',
      standard: 'ISO/IEC 14443 Generic',
      frequency: '13.56 MHz (HF)',
      description: 'Contactless high-frequency radio frequency identification tag.',
      cloneable: true,
      requiresMagicUid: false,
    );
  }
}

class CardClassification {
  final String cardType;
  final String standard;
  final String frequency;
  final String description;
  final bool cloneable;
  final bool requiresMagicUid;

  const CardClassification({
    required this.cardType,
    required this.standard,
    required this.frequency,
    required this.description,
    required this.cloneable,
    required this.requiresMagicUid,
  });
}
