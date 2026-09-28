import 'ndef_record_item.dart';

/// Full representation of a scanned RFID / NFC card.
class RfidTagModel {
  final String id; // Formatted UID (e.g. 04:A2:3B:5C)
  final String rawUid; // Continuous Hex (e.g. 04A23B5C)
  final String name; // User customized name or card type
  final DateTime scannedAt;
  final String cardType;
  final String standard;
  final String frequency;
  final List<String> technologies;
  final int? memorySize;
  final bool isWritable;
  final bool canMakeReadOnly;
  final List<NdefRecordItem> ndefRecords;
  final Map<int, String> sectorData; // e.g. sectorIndex -> Hex representation
  final bool isFavorite;
  final String? notes;
  final int cloneCount;

  const RfidTagModel({
    required this.id,
    required this.rawUid,
    required this.name,
    required this.scannedAt,
    required this.cardType,
    required this.standard,
    required this.frequency,
    required this.technologies,
    this.memorySize,
    this.isWritable = false,
    this.canMakeReadOnly = false,
    this.ndefRecords = const [],
    this.sectorData = const {},
    this.isFavorite = false,
    this.notes,
    this.cloneCount = 0,
  });

  RfidTagModel copyWith({
    String? id,
    String? rawUid,
    String? name,
    DateTime? scannedAt,
    String? cardType,
    String? standard,
    String? frequency,
    List<String>? technologies,
    int? memorySize,
    bool? isWritable,
    bool? canMakeReadOnly,
    List<NdefRecordItem>? ndefRecords,
    Map<int, String>? sectorData,
    bool? isFavorite,
    String? notes,
    int? cloneCount,
  }) {
    return RfidTagModel(
      id: id ?? this.id,
      rawUid: rawUid ?? this.rawUid,
      name: name ?? this.name,
      scannedAt: scannedAt ?? this.scannedAt,
      cardType: cardType ?? this.cardType,
      standard: standard ?? this.standard,
      frequency: frequency ?? this.frequency,
      technologies: technologies ?? this.technologies,
      memorySize: memorySize ?? this.memorySize,
      isWritable: isWritable ?? this.isWritable,
      canMakeReadOnly: canMakeReadOnly ?? this.canMakeReadOnly,
      ndefRecords: ndefRecords ?? this.ndefRecords,
      sectorData: sectorData ?? this.sectorData,
      isFavorite: isFavorite ?? this.isFavorite,
      notes: notes ?? this.notes,
      cloneCount: cloneCount ?? this.cloneCount,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'rawUid': rawUid,
    'name': name,
    'scannedAt': scannedAt.toIso8601String(),
    'cardType': cardType,
    'standard': standard,
    'frequency': frequency,
    'technologies': technologies,
    'memorySize': memorySize,
    'isWritable': isWritable,
    'canMakeReadOnly': canMakeReadOnly,
    'ndefRecords': ndefRecords.map((r) => r.toJson()).toList(),
    'sectorData': sectorData.map((k, v) => MapEntry(k.toString(), v)),
    'isFavorite': isFavorite,
    'notes': notes,
    'cloneCount': cloneCount,
  };

  factory RfidTagModel.fromJson(Map<String, dynamic> json) {
    final rawSectors = json['sectorData'] as Map<String, dynamic>? ?? {};
    final Map<int, String> parsedSectors = {};
    rawSectors.forEach((k, v) {
      final keyInt = int.tryParse(k);
      if (keyInt != null && v is String) {
        parsedSectors[keyInt] = v;
      }
    });

    final recordsList = (json['ndefRecords'] as List<dynamic>?)
            ?.map((e) => NdefRecordItem.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];

    return RfidTagModel(
      id: json['id'] as String? ?? 'UNKNOWN',
      rawUid: json['rawUid'] as String? ?? '',
      name: json['name'] as String? ?? 'RFID Tag',
      scannedAt: DateTime.tryParse(json['scannedAt'] as String? ?? '') ?? DateTime.now(),
      cardType: json['cardType'] as String? ?? 'Standard NFC Tag',
      standard: json['standard'] as String? ?? 'ISO 14443',
      frequency: json['frequency'] as String? ?? '13.56 MHz',
      technologies: (json['technologies'] as List<dynamic>?)?.cast<String>() ?? [],
      memorySize: json['memorySize'] as int?,
      isWritable: json['isWritable'] as bool? ?? false,
      canMakeReadOnly: json['canMakeReadOnly'] as bool? ?? false,
      ndefRecords: recordsList,
      sectorData: parsedSectors,
      isFavorite: json['isFavorite'] as bool? ?? false,
      notes: json['notes'] as String?,
      cloneCount: json['cloneCount'] as int? ?? 0,
    );
  }
}
