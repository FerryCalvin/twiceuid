import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:ndef_record/ndef_record.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager/nfc_manager_android.dart';
import '../models/ndef_record_item.dart';
import '../models/rfid_tag_model.dart';
import '../utils/hex_utils.dart';
import '../utils/rfid_classifier.dart';

/// Status of NFC hardware and session.
enum NfcSessionState {
  idle,
  checking,
  scanning,
  writing,
  cloning,
  completed,
  error,
}

/// Service handling all NFC/RFID hardware interactions, scanning, decoding, and writing.
class NfcService {
  static final NfcService instance = NfcService._internal();

  NfcService._internal();

  NfcSessionState _sessionState = NfcSessionState.idle;
  NfcSessionState get sessionState => _sessionState;

  bool _isSessionActive = false;
  bool get isSessionActive => _isSessionActive;

  /// Checks if NFC is supported and enabled on the current device.
  Future<NfcAvailability> checkAvailability() async {
    try {
      if (kIsWeb || (defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS)) {
        return NfcAvailability.unsupported;
      }
      return await NfcManager.instance.checkAvailability();
    } catch (_) {
      return NfcAvailability.unsupported;
    }
  }

  /// Starts scanning for any NFC / RFID tags nearby.
  Future<void> startTagScan({
    required Function(RfidTagModel tag) onTagScanned,
    required Function(String error) onError,
  }) async {
    if (_isSessionActive) {
      await stopSession();
    }

    final availability = await checkAvailability();
    if (availability == NfcAvailability.unsupported) {
      onError('NFC is not supported on this device.');
      return;
    }
    if (availability == NfcAvailability.disabled) {
      onError('NFC is turned OFF. Please enable NFC in your device settings.');
      return;
    }

    _sessionState = NfcSessionState.scanning;
    _isSessionActive = true;

    try {
      await NfcManager.instance.startSession(
        pollingOptions: {
          NfcPollingOption.iso14443,
          NfcPollingOption.iso15693,
          NfcPollingOption.iso18092,
        },
        invalidateAfterFirstReadIos: true,
        onDiscovered: (NfcTag tag) async {
          try {
            final tagModel = await _processDiscoveredTag(tag);
            _sessionState = NfcSessionState.completed;
            onTagScanned(tagModel);
          } catch (e) {
            _sessionState = NfcSessionState.error;
            onError('Error processing tag: $e');
          } finally {
            await stopSession();
          }
        },
      );
    } catch (e) {
      _sessionState = NfcSessionState.error;
      _isSessionActive = false;
      onError('Failed to start NFC scan: $e');
    }
  }

  /// Writes an NDEF message onto the next scanned tag.
  Future<void> writeNdef({
    required NdefMessage message,
    required VoidCallback onSuccess,
    required Function(String error) onError,
  }) async {
    if (_isSessionActive) {
      await stopSession();
    }

    final availability = await checkAvailability();
    if (availability != NfcAvailability.enabled) {
      onError('NFC must be enabled to write tags.');
      return;
    }

    _sessionState = NfcSessionState.writing;
    _isSessionActive = true;

    try {
      await NfcManager.instance.startSession(
        pollingOptions: {
          NfcPollingOption.iso14443,
          NfcPollingOption.iso15693,
          NfcPollingOption.iso18092,
        },
        alertMessageIos: 'Hold tag near device to write data.',
        onDiscovered: (NfcTag tag) async {
          try {
            final ndef = NdefAndroid.from(tag);
            if (ndef == null) {
              onError('Tag does not support NDEF format.');
              return;
            }
            if (!ndef.isWritable) {
              onError('Tag is write-protected or read-only.');
              return;
            }
            if (ndef.maxSize < message.byteLength) {
              onError('Payload (${message.byteLength}B) exceeds tag capacity (${ndef.maxSize}B).');
              return;
            }

            await ndef.writeNdefMessage(message);
            _sessionState = NfcSessionState.completed;
            onSuccess();
          } catch (e) {
            _sessionState = NfcSessionState.error;
            onError('Failed to write tag: $e');
          } finally {
            await stopSession();
          }
        },
      );
    } catch (e) {
      _sessionState = NfcSessionState.error;
      _isSessionActive = false;
      onError('Failed to start write session: $e');
    }
  }

  /// Clones a source tag to a writable target tag.
  /// If source has NDEF, writes NDEF payload.
  /// If source is Mifare Classic, attempts sector-by-sector copy.
  Future<void> cloneToTarget({
    required RfidTagModel sourceTag,
    required VoidCallback onSuccess,
    required Function(String error) onError,
  }) async {
    if (_isSessionActive) {
      await stopSession();
    }

    final availability = await checkAvailability();
    if (availability != NfcAvailability.enabled) {
      onError('NFC must be enabled to clone tags.');
      return;
    }

    _sessionState = NfcSessionState.cloning;
    _isSessionActive = true;

    try {
      await NfcManager.instance.startSession(
        pollingOptions: {
          NfcPollingOption.iso14443,
          NfcPollingOption.iso15693,
          NfcPollingOption.iso18092,
        },
        alertMessageIos: 'Hold blank / target tag near device to clone.',
        onDiscovered: (NfcTag targetTag) async {
          try {
            // Case 1: Source has NDEF records -> write NDEF
            if (sourceTag.ndefRecords.isNotEmpty) {
              final ndef = NdefAndroid.from(targetTag);
              if (ndef == null) {
                onError('Target card does not support NDEF format.');
                return;
              }
              if (!ndef.isWritable) {
                onError('Target card is locked or read-only.');
                return;
              }

              final records = sourceTag.ndefRecords.map((item) {
                return _createRecordFromItem(item);
              }).toList();

              await ndef.writeNdefMessage(NdefMessage(records: records));
              _sessionState = NfcSessionState.completed;
              onSuccess();
              return;
            }

            final targetMifare = MifareClassicAndroid.from(targetTag);
            final targetNdef = NdefAndroid.from(targetTag);

            // Standard factory keys
            final defaultKeys = [
              Uint8List.fromList([0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF]),
              Uint8List.fromList([0xA0, 0xA1, 0xA2, 0xA3, 0xA4, 0xA5]),
              Uint8List.fromList([0xD3, 0xF7, 0xD3, 0xF7, 0xD3, 0xF7]),
              Uint8List.fromList([0x00, 0x00, 0x00, 0x00, 0x00, 0x00]),
            ];

            // Case 1: Target is MIFARE Classic (Supports CUID Gen2 UID modification)
            if (targetMifare != null) {
              final uidBytes = HexUtils.hexToBytes(sourceTag.rawUid);
              bool uidWritten = false;

              // Step 1: Write UID to Sector 0 Block 0 (CUID Gen2 writing)
              if (uidBytes != null && uidBytes.length >= 4) {
                bool authSec0 = false;
                for (final key in defaultKeys) {
                  try {
                    authSec0 = await targetMifare.authenticateSectorWithKeyA(
                      sectorIndex: 0,
                      key: key,
                    );
                    if (authSec0) break;
                  } catch (e) {
                    authSec0 = false;
                    break;
                  }
                }

                if (authSec0) {
                  try {
                    final existingBlock0 = await targetMifare.readBlock(blockIndex: 0);
                    final newBlock0 = Uint8List.fromList(existingBlock0);
                    // Copy 4-byte UID
                    newBlock0[0] = uidBytes[0];
                    newBlock0[1] = uidBytes[1];
                    newBlock0[2] = uidBytes[2];
                    newBlock0[3] = uidBytes[3];
                    // Compute BCC checksum (UID0 ^ UID1 ^ UID2 ^ UID3)
                    newBlock0[4] = uidBytes[0] ^ uidBytes[1] ^ uidBytes[2] ^ uidBytes[3];

                    // Write Block 0 (Works on CUID / Magic UID Gen2 cards)
                    await targetMifare.writeBlock(
                      blockIndex: 0,
                      data: newBlock0,
                    );
                    uidWritten = true;
                  } catch (e) {
                    // Block 0 write failed: standard locked card (not CUID)
                    debugPrint('Block 0 write failed (target is not CUID): $e');
                  }
                }
              }

              // Step 2: Write sector payloads if available
              int sectorsWritten = 0;
              if (sourceTag.sectorData.isNotEmpty) {
                for (final entry in sourceTag.sectorData.entries) {
                  final sectorIndex = entry.key;
                  final hexData = entry.value;
                  final bytes = HexUtils.hexToBytes(hexData);
                  if (bytes == null || bytes.length < 16) continue;

                  bool authSuccess = false;
                  for (final key in defaultKeys) {
                    try {
                      authSuccess = await targetMifare.authenticateSectorWithKeyA(
                        sectorIndex: sectorIndex,
                        key: key,
                      );
                      if (authSuccess) break;
                    } catch (_) {
                      authSuccess = false;
                      break;
                    }
                  }

                  if (authSuccess) {
                    final startBlock = sectorIndex * 4;
                    if (sectorIndex != 0) {
                      try {
                        await targetMifare.writeBlock(
                          blockIndex: startBlock,
                          data: bytes.sublist(0, 16),
                        );
                        sectorsWritten++;
                      } catch (e) {
                        debugPrint('Write sector $sectorIndex failed: $e');
                      }
                    }
                  }
                }
              }

              // Step 3: Write NDEF message if source has NDEF and target supports NDEF
              if (sourceTag.ndefRecords.isNotEmpty && targetNdef != null && targetNdef.isWritable) {
                try {
                  final records = sourceTag.ndefRecords.map((item) => _createRecordFromItem(item)).toList();
                  await targetNdef.writeNdefMessage(NdefMessage(records: records));
                } catch (e) {
                  debugPrint('NDEF write failed: $e');
                }
              }

              // Evaluate result
              if (uidWritten) {
                _sessionState = NfcSessionState.completed;
                onSuccess();
                return;
              } else if (sectorsWritten > 0) {
                _sessionState = NfcSessionState.completed;
                onError('⚠️ Sektor data berhasil disalin ($sectorsWritten sektor), namun nomor UID (Blok 0) GAGAL diubah.\n'
                    'Kartu target Anda memiliki Blok 0 yang terkunci pabrik (Bukan kartu CUID Gen2). '
                    'Autogate yang memeriksa UID fisik akan menolak kartu ini.');
                return;
              } else if (!uidWritten && sourceTag.sectorData.isEmpty && sourceTag.ndefRecords.isEmpty) {
                onError('Gagal mengubah UID: Kartu target terkunci pabrik (Bukan CUID Gen2).\n'
                    'Gunakan kartu kosongan bertipe CUID (Magic Gen2) untuk mengubah nomor fisik UID.');
                return;
              }
            }

            // Case 2: Target is standard NDEF tag and source has NDEF records
            if (targetNdef != null && sourceTag.ndefRecords.isNotEmpty) {
              if (!targetNdef.isWritable) {
                onError('Kartu target terkunci atau Read-Only.');
                return;
              }
              final records = sourceTag.ndefRecords.map((item) => _createRecordFromItem(item)).toList();
              await targetNdef.writeNdefMessage(NdefMessage(records: records));
              _sessionState = NfcSessionState.completed;
              onSuccess();
              return;
            }

            onError('Gagal kloning: Kartu target tidak kompatibel atau terkunci pabrik. Untuk kloning akses gerbang (UID), gunakan kartu CUID (Gen2 Magic Tag).');
          } catch (e) {
            _sessionState = NfcSessionState.error;
            final errStr = e.toString();
            if (errStr.contains('TagLostException') || errStr.contains('Tag was lost')) {
              onError('Koneksi kartu terputus (Tag was lost):\n'
                  '1. Tahan kartu tetap menempel rapat dan diam di dekat modul kamera belakang selama 2-3 detik.\n'
                  '2. Jika kartu target adalah Gen1a (UID tag lama), kartu akan otomatis memutus koneksi (HALT) saat menerima sinyal HP. Gunakan kartu bertipe CUID (Gen2).');
            } else {
              onError('Cloning failed: $e\nCatatan: Penulisan nomor UID memerlukan kartu CUID (Gen2).');
            }
          } finally {
            await stopSession();
          }
        },
      );
    } catch (e) {
      _sessionState = NfcSessionState.error;
      _isSessionActive = false;
      onError('Failed to start clone session: $e');
    }
  }

  /// Completely formats/erases an RFID tag:
  /// - For MIFARE Classic / CUID: zeroes out data blocks in sectors 1-15, zeroes blocks 1-2 in sector 0,
  ///   restores default factory transport keys (FF..FF), and optionally resets CUID UID to default.
  /// - For NDEF tags: writes an empty NDEF message to clear stored records.
  Future<void> eraseCard({
    required VoidCallback onSuccess,
    required Function(String error) onError,
    bool resetCuidUid = false,
  }) async {
    if (_isSessionActive) {
      await stopSession();
    }

    final availability = await checkAvailability();
    if (availability != NfcAvailability.enabled) {
      onError('NFC harus aktif untuk menghapus kartu.');
      return;
    }

    _sessionState = NfcSessionState.writing;
    _isSessionActive = true;

    try {
      await NfcManager.instance.startSession(
        pollingOptions: {
          NfcPollingOption.iso14443,
          NfcPollingOption.iso15693,
          NfcPollingOption.iso18092,
        },
        alertMessageIos: 'Hold tag near device to format / erase.',
        onDiscovered: (NfcTag tag) async {
          try {
            final targetMifare = MifareClassicAndroid.from(tag);
            final targetNdef = NdefAndroid.from(tag);

            final defaultKeys = [
              Uint8List.fromList([0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF]),
              Uint8List.fromList([0xA0, 0xA1, 0xA2, 0xA3, 0xA4, 0xA5]),
              Uint8List.fromList([0xD3, 0xF7, 0xD3, 0xF7, 0xD3, 0xF7]),
              Uint8List.fromList([0x00, 0x00, 0x00, 0x00, 0x00, 0x00]),
            ];

            int sectorsErased = 0;
            bool ndefCleared = false;
            bool uidReset = false;

            // 1. Wipe MIFARE Classic
            if (targetMifare != null) {
              final zeroBlock = Uint8List(16); // 16 zero bytes
              // Standard factory transport trailer: Key A: FF..FF, Access: FF 07 80 69, Key B: FF..FF
              final defaultTrailer = Uint8List.fromList([
                0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
                0xFF, 0x07, 0x80, 0x69,
                0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
              ]);

              // Reset CUID UID to default test UID (01:02:03:04) if requested
              if (resetCuidUid) {
                try {
                  bool authSec0 = false;
                  for (final key in defaultKeys) {
                    try {
                      authSec0 = await targetMifare.authenticateSectorWithKeyA(
                        sectorIndex: 0,
                        key: key,
                      );
                      if (authSec0) break;
                    } catch (_) {}
                  }

                  if (authSec0) {
                    final defaultBlock0 = Uint8List.fromList([
                      0x01, 0x02, 0x03, 0x04, 0x04, 0x08, 0x04, 0x00,
                      0xC1, 0x14, 0x11, 0x47, 0x00, 0x00, 0x00, 0x00,
                    ]);
                    await targetMifare.writeBlock(blockIndex: 0, data: defaultBlock0);
                    uidReset = true;
                  }
                } catch (_) {
                  // Not CUID or Block 0 locked
                }
              }

              for (int s = 0; s < targetMifare.sectorCount && s < 16; s++) {
                bool auth = false;
                for (final key in defaultKeys) {
                  try {
                    auth = await targetMifare.authenticateSectorWithKeyA(
                      sectorIndex: s,
                      key: key,
                    );
                    if (auth) break;
                  } catch (_) {}
                }

                if (auth) {
                  final startBlock = s * 4;
                  if (s == 0) {
                    // Wipe Block 1 & 2 of Sector 0
                    try {
                      await targetMifare.writeBlock(blockIndex: 1, data: zeroBlock);
                      await targetMifare.writeBlock(blockIndex: 2, data: zeroBlock);
                      sectorsErased++;
                    } catch (_) {}
                  } else {
                    // Sectors 1 to 15: wipe block 0, 1, 2 and restore trailer
                    try {
                      await targetMifare.writeBlock(blockIndex: startBlock, data: zeroBlock);
                      await targetMifare.writeBlock(blockIndex: startBlock + 1, data: zeroBlock);
                      await targetMifare.writeBlock(blockIndex: startBlock + 2, data: zeroBlock);
                      await targetMifare.writeBlock(blockIndex: startBlock + 3, data: defaultTrailer);
                      sectorsErased++;
                    } catch (_) {}
                  }
                }
              }
            }

            // 2. Clear NDEF
            if (targetNdef != null && targetNdef.isWritable) {
              try {
                await targetNdef.writeNdefMessage(const NdefMessage(records: []));
                ndefCleared = true;
              } catch (_) {}
            }

            if (sectorsErased > 0 || ndefCleared || uidReset) {
              _sessionState = NfcSessionState.completed;
              onSuccess();
              return;
            } else {
              onError('Tidak dapat menghapus kartu: Sektor terkunci dengan kunci non-default atau tipe kartu tidak didukung.');
            }
          } catch (e) {
            _sessionState = NfcSessionState.error;
            final errStr = e.toString();
            if (errStr.contains('TagLostException') || errStr.contains('Tag was lost')) {
              onError('Koneksi terputus saat proses hapus (Tag was lost).\nTahan kartu tetap menempel rapat.');
            } else {
              onError('Gagal menghapus kartu: $e');
            }
          } finally {
            await stopSession();
          }
        },
      );
    } catch (e) {
      _sessionState = NfcSessionState.error;
      _isSessionActive = false;
      onError('Gagal memulai sesi penghapusan: $e');
    }
  }

  /// Stops any running NFC polling session.
  Future<void> stopSession() async {
    try {
      if (_isSessionActive) {
        await NfcManager.instance.stopSession();
      }
    } catch (_) {
      // Ignore cleanup error
    } finally {
      _isSessionActive = false;
      _sessionState = NfcSessionState.idle;
    }
  }

  /// Internal tag processor to extract all card data.
  Future<RfidTagModel> _processDiscoveredTag(NfcTag tag) async {
    final tagAndroid = NfcTagAndroid.from(tag);
    final idBytes = tagAndroid?.id ?? Uint8List(0);
    final formattedId = HexUtils.formatBytes(idBytes);
    final rawHexUid = HexUtils.bytesToHex(idBytes);
    final techList = tagAndroid?.techList ?? [];

    int? memorySize;
    bool isWritable = false;
    bool canMakeReadOnly = false;
    final List<NdefRecordItem> ndefRecords = [];
    final Map<int, String> sectorData = {};

    // 1. Check NDEF
    final ndef = NdefAndroid.from(tag);
    if (ndef != null) {
      memorySize = ndef.maxSize;
      isWritable = ndef.isWritable;
      canMakeReadOnly = ndef.canMakeReadOnly;

      final message = ndef.cachedNdefMessage ?? await ndef.getNdefMessage();
      if (message != null) {
        for (final record in message.records) {
          ndefRecords.add(NdefRecordItem.fromNdefRecord(record));
        }
      }
    }

    // 2. Check MIFARE Classic
    final mifare = MifareClassicAndroid.from(tag);
    if (mifare != null) {
      memorySize = mifare.size;
      isWritable = true;

      // Try reading sectors with standard keys
      final defaultKeys = [
        Uint8List.fromList([0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF]),
        Uint8List.fromList([0xA0, 0xA1, 0xA2, 0xA3, 0xA4, 0xA5]),
        Uint8List.fromList([0xD3, 0xF7, 0xD3, 0xF7, 0xD3, 0xF7]),
        Uint8List.fromList([0x00, 0x00, 0x00, 0x00, 0x00, 0x00]),
      ];
      final maxSectorsToScan = mifare.sectorCount < 16 ? mifare.sectorCount : 16;
      for (int s = 0; s < maxSectorsToScan; s++) {
        try {
          bool authed = false;
          for (final key in defaultKeys) {
            authed = await mifare.authenticateSectorWithKeyA(
              sectorIndex: s,
              key: key,
            );
            if (authed) break;
          }
          if (authed) {
            final blockBytes = await mifare.readBlock(blockIndex: s * 4);
            sectorData[s] = HexUtils.formatBytes(blockBytes, separator: ' ');
          }
        } catch (_) {
          // Sector read failed or key mismatch
        }
      }
    }

    // 3. Classify card
    final classification = RfidClassifier.classify(
      techList: techList,
      memorySize: memorySize,
    );

    return RfidTagModel(
      id: formattedId,
      rawUid: rawHexUid,
      name: classification.cardType,
      scannedAt: DateTime.now(),
      cardType: classification.cardType,
      standard: classification.standard,
      frequency: classification.frequency,
      technologies: techList,
      memorySize: memorySize,
      isWritable: isWritable,
      canMakeReadOnly: canMakeReadOnly,
      ndefRecords: ndefRecords,
      sectorData: sectorData,
    );
  }

  // Record factory helpers

  /// Creates a standard UTF-8 NDEF Text Record.
  static NdefRecord createTextRecord(String text, {String languageCode = 'en'}) {
    final langBytes = ascii.encode(languageCode);
    final textBytes = utf8.encode(text);
    final statusByte = langBytes.length & 0x3F;

    final payload = Uint8List(1 + langBytes.length + textBytes.length);
    payload[0] = statusByte;
    payload.setRange(1, 1 + langBytes.length, langBytes);
    payload.setRange(1 + langBytes.length, payload.length, textBytes);

    return NdefRecord(
      typeNameFormat: TypeNameFormat.wellKnown,
      type: Uint8List.fromList([0x54]), // 'T'
      identifier: Uint8List(0),
      payload: payload,
    );
  }

  /// Creates a standard NDEF URI Record.
  static NdefRecord createUriRecord(String uri) {
    int prefixCode = 0x00;
    String trimmedUri = uri;

    const prefixMap = {
      'https://www.': 0x02,
      'http://www.': 0x01,
      'https://': 0x04,
      'http://': 0x03,
      'tel:': 0x05,
      'mailto:': 0x06,
    };

    for (final entry in prefixMap.entries) {
      if (uri.startsWith(entry.key)) {
        prefixCode = entry.value;
        trimmedUri = uri.substring(entry.key.length);
        break;
      }
    }

    final uriBytes = utf8.encode(trimmedUri);
    final payload = Uint8List(1 + uriBytes.length);
    payload[0] = prefixCode;
    payload.setRange(1, payload.length, uriBytes);

    return NdefRecord(
      typeNameFormat: TypeNameFormat.wellKnown,
      type: Uint8List.fromList([0x55]), // 'U'
      identifier: Uint8List(0),
      payload: payload,
    );
  }

  static NdefRecord _createRecordFromItem(NdefRecordItem item) {
    if (item.recordType.contains('URI')) {
      return createUriRecord(item.content);
    }
    return createTextRecord(item.content);
  }
}
