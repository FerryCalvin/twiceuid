import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ndef_record_item.dart';
import '../models/rfid_tag_model.dart';

/// Service responsible for persisting scanned and cloned RFID tags to local storage.
class TagStorageService {
  static const String _storageKey = 'saved_rfid_tags_v1';
  static TagStorageService? _instance;

  final SharedPreferences _prefs;

  TagStorageService._(this._prefs);

  /// Initializes the service instance with SharedPreferences.
  static Future<TagStorageService> init() async {
    if (_instance != null) return _instance!;
    final prefs = await SharedPreferences.getInstance();
    final service = TagStorageService._(prefs);
    await service._seedInitialSamplesIfEmpty();
    _instance = service;
    return service;
  }

  /// Returns the singleton instance if initialized.
  static TagStorageService get instance {
    if (_instance == null) {
      throw StateError('TagStorageService is not initialized. Call TagStorageService.init() first.');
    }
    return _instance!;
  }

  /// Retrieves all saved tags sorted by most recently scanned/updated first.
  List<RfidTagModel> getTags() {
    final rawList = _prefs.getStringList(_storageKey) ?? [];
    final List<RfidTagModel> tags = [];
    for (final jsonStr in rawList) {
      try {
        final map = json.decode(jsonStr) as Map<String, dynamic>;
        tags.add(RfidTagModel.fromJson(map));
      } catch (_) {
        // Skip corrupted items
      }
    }
    tags.sort((a, b) => b.scannedAt.compareTo(a.scannedAt));
    return tags;
  }

  /// Saves a new tag or updates an existing tag with the same UID.
  Future<void> saveTag(RfidTagModel tag) async {
    final tags = getTags();
    final index = tags.indexWhere((t) => t.id == tag.id);
    if (index >= 0) {
      tags[index] = tag;
    } else {
      tags.insert(0, tag);
    }
    await _saveList(tags);
  }

  /// Deletes a tag by its UID.
  Future<void> deleteTag(String id) async {
    final tags = getTags()..removeWhere((t) => t.id == id);
    await _saveList(tags);
  }

  /// Toggles favorite status on a tag.
  Future<void> toggleFavorite(String id) async {
    final tags = getTags();
    final index = tags.indexWhere((t) => t.id == id);
    if (index >= 0) {
      tags[index] = tags[index].copyWith(isFavorite: !tags[index].isFavorite);
      await _saveList(tags);
    }
  }

  /// Increments the clone count of a source card.
  Future<void> incrementCloneCount(String id) async {
    final tags = getTags();
    final index = tags.indexWhere((t) => t.id == id);
    if (index >= 0) {
      tags[index] = tags[index].copyWith(cloneCount: tags[index].cloneCount + 1);
      await _saveList(tags);
    }
  }

  /// Clears all stored tags.
  Future<void> clearAll() async {
    await _prefs.remove(_storageKey);
  }

  Future<void> _saveList(List<RfidTagModel> tags) async {
    final rawList = tags.map((t) => json.encode(t.toJson())).toList();
    await _prefs.setStringList(_storageKey, rawList);
  }

  /// Seeds default demo tags so the user can test cloning and viewing immediately.
  Future<void> _seedInitialSamplesIfEmpty() async {
    if (_prefs.containsKey(_storageKey)) return;

    final samples = [
      RfidTagModel(
        id: '04:7B:A2:8F:90:1C:80',
        rawUid: '047BA28F901C80',
        name: 'Office Access Fob',
        scannedAt: DateTime.now().subtract(const Duration(hours: 3)),
        cardType: 'MIFARE Classic 1K',
        standard: 'ISO/IEC 14443-3 Type A',
        frequency: '13.56 MHz (HF)',
        technologies: ['android.nfc.tech.NfcA', 'android.nfc.tech.MifareClassic'],
        memorySize: 1024,
        isWritable: true,
        isFavorite: true,
        notes: 'Main building front turnstile & parking gate access badge.',
        sectorData: {
          0: '04 7B A2 8F 90 08 04 00 62 63 64 65 66 67 68 69',
          1: 'A0 A1 A2 A3 A4 A5 FF 07 80 69 FF FF FF FF FF FF',
        },
      ),
      RfidTagModel(
        id: '04:A5:12:3E:68:5B:80',
        rawUid: '04A5123E685B80',
        name: 'Smart Business Card',
        scannedAt: DateTime.now().subtract(const Duration(days: 1)),
        cardType: 'NXP NTAG213',
        standard: 'ISO/IEC 14443-3 Type A / NFC Forum Type 2',
        frequency: '13.56 MHz (HF)',
        technologies: ['android.nfc.tech.NfcA', 'android.nfc.tech.Ndef'],
        memorySize: 144,
        isWritable: true,
        isFavorite: false,
        notes: 'Personal website and digital portfolio link.',
        ndefRecords: const [
          NdefRecordItem(
            recordType: 'URI / Web Link',
            format: 'wellKnown',
            title: 'URI Record',
            content: 'https://github.com',
            rawHex: '01 67 69 74 68 75 62 2E 63 6F 6D',
          ),
        ],
      ),
      RfidTagModel(
        id: '04:E1:92:44:11:32:80',
        rawUid: '04E19244113280',
        name: 'Amiibo Backup Token',
        scannedAt: DateTime.now().subtract(const Duration(days: 2)),
        cardType: 'NXP NTAG215 (Amiibo Compatible)',
        standard: 'ISO/IEC 14443-3 Type A / NFC Forum Type 2',
        frequency: '13.56 MHz (HF)',
        technologies: ['android.nfc.tech.NfcA', 'android.nfc.tech.MifareUltralight', 'android.nfc.tech.Ndef'],
        memorySize: 504,
        isWritable: false,
        canMakeReadOnly: true,
        isFavorite: true,
        notes: 'Backup token for Switch games.',
      ),
    ];

    await _saveList(samples);
  }
}
