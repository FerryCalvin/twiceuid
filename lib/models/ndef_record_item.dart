import 'dart:convert';
import 'dart:typed_data';
import 'package:ndef_record/ndef_record.dart';
import '../utils/hex_utils.dart';

/// Represents a parsed, user-readable NDEF record.
class NdefRecordItem {
  final String recordType;
  final String format;
  final String title;
  final String content;
  final String rawHex;

  const NdefRecordItem({
    required this.recordType,
    required this.format,
    required this.title,
    required this.content,
    required this.rawHex,
  });

  /// Factory constructor to parse raw [NdefRecord] into a readable item.
  factory NdefRecordItem.fromNdefRecord(NdefRecord record) {
    final formatStr = record.typeNameFormat.name;
    final typeStr = String.fromCharCodes(record.type);
    final rawHex = HexUtils.formatBytes(record.payload, separator: ' ');

    // Well-Known Text Record (type 'T')
    if (record.typeNameFormat == TypeNameFormat.wellKnown && typeStr == 'T') {
      final text = _decodeTextPayload(record.payload);
      return NdefRecordItem(
        recordType: 'Text',
        format: formatStr,
        title: 'Text Record',
        content: text,
        rawHex: rawHex,
      );
    }

    // Well-Known URI Record (type 'U')
    if (record.typeNameFormat == TypeNameFormat.wellKnown && typeStr == 'U') {
      final uri = _decodeUriPayload(record.payload);
      return NdefRecordItem(
        recordType: 'URI / Web Link',
        format: formatStr,
        title: 'URI Record',
        content: uri,
        rawHex: rawHex,
      );
    }

    // Media Record (MIME)
    if (record.typeNameFormat == TypeNameFormat.media) {
      String content;
      try {
        content = utf8.decode(record.payload);
      } catch (_) {
        content = HexUtils.bytesToAscii(record.payload);
      }
      return NdefRecordItem(
        recordType: 'MIME ($typeStr)',
        format: formatStr,
        title: 'Media Payload',
        content: content,
        rawHex: rawHex,
      );
    }

    // Absolute URI
    if (record.typeNameFormat == TypeNameFormat.absoluteUri) {
      return NdefRecordItem(
        recordType: 'Absolute URI',
        format: formatStr,
        title: typeStr,
        content: utf8.decode(record.payload, allowMalformed: true),
        rawHex: rawHex,
      );
    }

    // Default Fallback
    return NdefRecordItem(
      recordType: typeStr.isNotEmpty ? typeStr : 'Unknown',
      format: formatStr,
      title: 'Raw Data',
      content: HexUtils.bytesToAscii(record.payload),
      rawHex: rawHex,
    );
  }

  static String _decodeTextPayload(Uint8List payload) {
    if (payload.isEmpty) return '';
    final status = payload[0];
    final isUtf16 = (status & 0x80) != 0;
    final langCodeLength = status & 0x3F;

    if (payload.length < 1 + langCodeLength) return '';
    final textBytes = payload.sublist(1 + langCodeLength);

    try {
      return isUtf16 ? String.fromCharCodes(textBytes) : utf8.decode(textBytes, allowMalformed: true);
    } catch (_) {
      return HexUtils.bytesToAscii(textBytes);
    }
  }

  static String _decodeUriPayload(Uint8List payload) {
    if (payload.isEmpty) return '';
    final prefixCode = payload[0];
    final uriBytes = payload.sublist(1);
    final uriString = utf8.decode(uriBytes, allowMalformed: true);

    const prefixes = [
      '',
      'http://www.',
      'https://www.',
      'http://',
      'https://',
      'tel:',
      'mailto:',
      'ftp://anonymous:anonymous@',
      'ftp://ftp.',
      'ftps://',
      'sftp://',
      'smb://',
      'nfs://',
      'ftp://',
      'dav://',
      'news:',
      'telnet://',
      'imap:',
      'rtsp://',
      'urn:',
      'pop:',
      'sip:',
      'sips:',
      'tftp:',
      'btspp://',
      'btl2cap://',
      'btgoep://',
      'tcpobex://',
      'irdaobex://',
      'file://',
      'urn:epc:id:',
      'urn:epc:tag:',
      'urn:epc:pat:',
      'urn:epc:raw:',
      'urn:epc:',
      'urn:nfc:',
    ];

    final prefix = (prefixCode < prefixes.length) ? prefixes[prefixCode] : '';
    return '$prefix$uriString';
  }

  Map<String, dynamic> toJson() => {
    'recordType': recordType,
    'format': format,
    'title': title,
    'content': content,
    'rawHex': rawHex,
  };

  factory NdefRecordItem.fromJson(Map<String, dynamic> json) => NdefRecordItem(
    recordType: json['recordType'] as String? ?? 'Unknown',
    format: json['format'] as String? ?? 'wellKnown',
    title: json['title'] as String? ?? 'Record',
    content: json['content'] as String? ?? '',
    rawHex: json['rawHex'] as String? ?? '',
  );
}
