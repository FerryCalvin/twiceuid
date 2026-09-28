import 'dart:typed_data';

/// Utility methods for hexadecimal and byte array conversions.
class HexUtils {
  /// Converts a byte array to a hex string with optional separator (e.g. "04:A2:3B:5C").
  static String formatBytes(List<int>? bytes, {String separator = ':'}) {
    if (bytes == null || bytes.isEmpty) return 'N/A';
    return bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(separator);
  }

  /// Converts a byte array to a continuous uppercase hex string.
  static String bytesToHex(List<int>? bytes) {
    if (bytes == null || bytes.isEmpty) return '';
    return bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join();
  }

  /// Converts a hex string into a Uint8List.
  static Uint8List? hexToBytes(String hex) {
    final clean = hex.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
    if (clean.length % 2 != 0) return null;
    final result = Uint8List(clean.length ~/ 2);
    for (int i = 0; i < clean.length; i += 2) {
      final byte = int.tryParse(clean.substring(i, i + 2), radix: 16);
      if (byte == null) return null;
      result[i ~/ 2] = byte;
    }
    return result;
  }

  /// Formats bytes as formatted ASCII string (replacing non-printables with dots).
  static String bytesToAscii(List<int>? bytes) {
    if (bytes == null || bytes.isEmpty) return '';
    return bytes.map((b) {
      if (b >= 32 && b <= 126) {
        return String.fromCharCode(b);
      }
      return '.';
    }).join();
  }

  /// Generates a side-by-side Hex & ASCII dump representation with offset index.
  static List<HexDumpLine> generateHexDump(List<int> bytes, {int bytesPerLine = 16}) {
    final List<HexDumpLine> lines = [];
    for (int i = 0; i < bytes.length; i += bytesPerLine) {
      final end = (i + bytesPerLine < bytes.length) ? i + bytesPerLine : bytes.length;
      final slice = bytes.sublist(i, end);
      
      final hexPart = slice
          .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
          .join(' ');
      final asciiPart = bytesToAscii(slice);
      
      lines.add(HexDumpLine(
        offset: i.toRadixString(16).padLeft(4, '0').toUpperCase(),
        hex: hexPart.padRight(bytesPerLine * 3 - 1),
        ascii: asciiPart,
      ));
    }
    return lines;
  }
}

class HexDumpLine {
  final String offset;
  final String hex;
  final String ascii;

  const HexDumpLine({
    required this.offset,
    required this.hex,
    required this.ascii,
  });
}
