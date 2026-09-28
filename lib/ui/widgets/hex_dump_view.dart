import 'package:flutter/material.dart';
import '../../utils/hex_utils.dart';
import '../theme.dart';

/// Clean monospace hex and ASCII data inspector view.
class HexDumpView extends StatelessWidget {
  final List<int> bytes;
  final String title;

  const HexDumpView({
    super.key,
    required this.bytes,
    this.title = 'Raw Memory Dump',
  });

  @override
  Widget build(BuildContext context) {
    final lines = HexUtils.generateHexDump(bytes);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF090D13),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.darkBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title.toUpperCase(),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.cyanAccent,
                  letterSpacing: 1.0,
                ),
              ),
              Text(
                '${bytes.length} BYTES',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.white38,
                ),
              ),
            ],
          ),
          const Divider(color: AppTheme.darkBorder, height: 16),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: lines.map((line) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2.0),
                  child: Row(
                    children: [
                      // Offset (e.g. 0000)
                      Text(
                        '${line.offset}  ',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: AppTheme.amberAccent,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      // Hex (e.g. 04 A2 3B ...)
                      Text(
                        '${line.hex}  ',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: Colors.white70,
                        ),
                      ),
                      // ASCII representation
                      Text(
                        '|${line.ascii}|',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: AppTheme.emeraldAccent,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}
