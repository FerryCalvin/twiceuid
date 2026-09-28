import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nfc_manager/nfc_manager.dart';
import '../../models/rfid_tag_model.dart';
import '../../services/nfc_service.dart';
import '../../services/tag_storage_service.dart';
import '../../utils/hex_utils.dart';
import '../theme.dart';
import '../widgets/hex_dump_view.dart';
import '../widgets/radar_animation.dart';

/// Screen for scanning and deep inspection of RFID / NFC cards.
class ScanScreen extends StatefulWidget {
  final Function(RfidTagModel tag)? onCloneRequested;
  final Function(RfidTagModel tag)? onGateTestRequested;

  const ScanScreen({
    super.key,
    this.onCloneRequested,
    this.onGateTestRequested,
  });

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final NfcService _nfcService = NfcService.instance;
  NfcAvailability _availability = NfcAvailability.disabled;
  bool _isCheckingAvailability = true;
  RfidTagModel? _lastScannedTag;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _checkNfcStatus();
  }

  Future<void> _checkNfcStatus() async {
    setState(() => _isCheckingAvailability = true);
    final status = await _nfcService.checkAvailability();
    if (mounted) {
      setState(() {
        _availability = status;
        _isCheckingAvailability = false;
      });
    }
  }

  void _startScanning() {
    setState(() {
      _errorMessage = null;
    });

    _nfcService.startTagScan(
      onTagScanned: (tag) async {
        if (!mounted) return;
        HapticFeedback.heavyImpact();
        setState(() {
          _lastScannedTag = tag;
        });
        await TagStorageService.instance.saveTag(tag);
        _showTagDetailsDialog(tag);
      },
      onError: (error) {
        if (!mounted) return;
        HapticFeedback.vibrate();
        setState(() {
          _errorMessage = error;
        });
      },
    );
    setState(() {});
  }

  void _stopScanning() {
    _nfcService.stopSession();
    setState(() {});
  }

  /// Generates a realistic simulated tag for testing in emulators or desktop without physical NFC.
  void _simulateScan() {
    final random = math.Random();
    final sampleUids = [
      '04:A1:8B:23:44:5F:80',
      '53:8D:1C:2B',
      '04:66:FE:91:20:41:80',
      '1B:88:AC:30',
    ];
    final selectedUid = sampleUids[random.nextInt(sampleUids.length)];
    final cleanUid = selectedUid.replaceAll(':', '');

    final simulatedTag = RfidTagModel(
      id: selectedUid,
      rawUid: cleanUid,
      name: selectedUid.length > 11 ? 'MIFARE Ultralight EV1' : 'MIFARE Classic 1K',
      scannedAt: DateTime.now(),
      cardType: selectedUid.length > 11 ? 'NXP NTAG215 (Amiibo Compatible)' : 'MIFARE Classic 1K',
      standard: 'ISO/IEC 14443-3 Type A',
      frequency: '13.56 MHz (HF)',
      technologies: ['android.nfc.tech.NfcA', 'android.nfc.tech.MifareClassic', 'android.nfc.tech.Ndef'],
      memorySize: selectedUid.length > 11 ? 504 : 1024,
      isWritable: true,
      canMakeReadOnly: true,
      notes: 'Simulated Tag for rapid UI and cloning verification.',
      sectorData: {
        0: '04 A1 8B 23 44 08 04 00 62 63 64 65 66 67 68 69',
        1: 'A0 A1 A2 A3 A4 A5 FF 07 80 69 FF FF FF FF FF FF',
      },
    );

    HapticFeedback.lightImpact();
    setState(() {
      _lastScannedTag = simulatedTag;
    });
    TagStorageService.instance.saveTag(simulatedTag);
    _showTagDetailsDialog(simulatedTag);
  }

  void _showTagDetailsDialog(RfidTagModel tag) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _TagDetailBottomSheet(
        tag: tag,
        onClone: () {
          Navigator.pop(context);
          if (widget.onCloneRequested != null) {
            widget.onCloneRequested!(tag);
          }
        },
        onGateTest: () {
          Navigator.pop(context);
          if (widget.onGateTestRequested != null) {
            widget.onGateTestRequested!(tag);
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isScanning = _nfcService.isSessionActive;

    return Scaffold(
      appBar: AppBar(
        title: const Text('RFID / NFC SCANNER'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, size: 20),
            tooltip: 'Refresh NFC Status',
            onPressed: _checkNfcStatus,
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Hardware Status Banner
              _buildHardwareStatusBar(),
              const SizedBox(height: 32),

              // Animated Radar Centerpiece
              RadarAnimation(
                isScanning: isScanning,
                size: 240,
              ),

              const SizedBox(height: 28),

              // Status Text & Instructions
              Text(
                isScanning
                    ? 'SCANNING FOR CARDS...'
                    : 'READY TO SCAN',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: isScanning ? AppTheme.cyanAccent : Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                isScanning
                    ? 'Hold your RFID fob, keycard, or NFC tag against the back of your phone.'
                    : 'Tap "START SCAN" or use "Simulate Tag" to inspect card memory.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: Colors.white60,
                  height: 1.4,
                ),
              ),

              if (_errorMessage != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.crimsonAccent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.crimsonAccent.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: AppTheme.crimsonAccent, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(color: AppTheme.crimsonAccent, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 32),

              // Action Buttons
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isScanning ? AppTheme.crimsonAccent : AppTheme.cyanAccent,
                        foregroundColor: isScanning ? Colors.white : Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      icon: Icon(isScanning ? Icons.stop : Icons.sensors),
                      label: Text(
                        isScanning ? 'STOP SCAN' : 'START SCAN',
                        style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.5),
                      ),
                      onPressed: isScanning ? _stopScanning : _startScanning,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 44),
                ),
                icon: const Icon(Icons.bug_report, size: 18),
                label: const Text('Simulate Tag Scan (Test Mode)'),
                onPressed: _simulateScan,
              ),

              if (_lastScannedTag != null) ...[
                const SizedBox(height: 28),
                const Divider(color: AppTheme.darkBorder),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'RECENTLY DETECTED CARD',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.grey.shade400,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: () => _showTagDetailsDialog(_lastScannedTag!),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.darkCard,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.cyanAccent.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.contactless, color: AppTheme.cyanAccent, size: 32),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _lastScannedTag!.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'UID: ${_lastScannedTag!.id}',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12,
                                  color: AppTheme.cyanAccent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.white38),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHardwareStatusBar() {
    if (_isCheckingAvailability) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: AppTheme.darkSurface,
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.cyanAccent),
            ),
            SizedBox(width: 8),
            Text('Checking NFC Controller...', style: TextStyle(fontSize: 12, color: Colors.white70)),
          ],
        ),
      );
    }

    final isAvailable = _availability == NfcAvailability.enabled;
    final color = isAvailable ? AppTheme.emeraldAccent : AppTheme.amberAccent;
    final label = _availability == NfcAvailability.enabled
        ? 'NFC Hardware: Ready & Active'
        : _availability == NfcAvailability.disabled
            ? 'NFC Hardware: Disabled in Settings'
            : 'NFC Hardware: Not Supported / Emulated';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(isAvailable ? Icons.check_circle : Icons.warning_amber, color: color, size: 14),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Detailed bottom sheet presenting all card specifications, technologies, and memory dump.
class _TagDetailBottomSheet extends StatelessWidget {
  final RfidTagModel tag;
  final VoidCallback onClone;
  final VoidCallback? onGateTest;

  const _TagDetailBottomSheet({
    required this.tag,
    required this.onClone,
    this.onGateTest,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.darkSurface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.cyanAccent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.credit_card, color: AppTheme.cyanAccent, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tag.name,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tag.cardType,
                      style: const TextStyle(fontSize: 13, color: AppTheme.cyanAccent),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white60),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),

          const SizedBox(height: 16),
          const Divider(color: AppTheme.darkBorder),

          // Scrollable details
          Expanded(
            child: ListView(
              children: [
                _buildInfoSection('IDENTIFIERS', [
                  _buildRow('UID (Hex)', tag.id, isMonospace: true, copyable: true, context: context),
                  _buildRow('Continuous Hex', tag.rawUid, isMonospace: true, copyable: true, context: context),
                  _buildRow('Standard', tag.standard),
                  _buildRow('Frequency', tag.frequency),
                ]),

                _buildInfoSection('MEMORY & ACCESS', [
                  _buildRow('Memory Capacity', tag.memorySize != null ? '${tag.memorySize} Bytes' : 'Unknown'),
                  _buildRow('Write Permission', tag.isWritable ? 'Writable (Unlocked)' : 'Read-Only / Protected'),
                  _buildRow('Lockable', tag.canMakeReadOnly ? 'Yes (Can make read-only)' : 'No'),
                ]),

                if (tag.technologies.isNotEmpty)
                  _buildInfoSection('TECHNOLOGIES DETECTED', [
                    Padding(
                      padding: const EdgeInsets.only(top: 4.0),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: tag.technologies.map((tech) {
                          final shortName = tech.split('.').last;
                          return Chip(
                            label: Text(shortName, style: const TextStyle(fontSize: 11)),
                            backgroundColor: AppTheme.darkCard,
                            side: const BorderSide(color: AppTheme.darkBorder),
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                          );
                        }).toList(),
                      ),
                    ),
                  ]),

                if (tag.ndefRecords.isNotEmpty) ...[
                  _buildInfoSection('NDEF PAYLOAD RECORDS (${tag.ndefRecords.length})', [
                    ...tag.ndefRecords.map((r) => Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.darkCard,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppTheme.darkBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    r.recordType,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.emeraldAccent,
                                      fontSize: 12,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    r.format,
                                    style: const TextStyle(color: Colors.white38, fontSize: 11),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                r.content,
                                style: const TextStyle(color: Colors.white, fontSize: 13),
                              ),
                            ],
                          ),
                        )),
                  ]),
                ],

                if (tag.sectorData.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'AUTHENTICATED SECTORS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.cyanAccent,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...tag.sectorData.entries.map((entry) {
                    final bytes = HexUtils.hexToBytes(entry.value) ?? Uint8List(0);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8.0),
                      child: HexDumpView(
                        bytes: bytes,
                        title: 'Sector ${entry.key}',
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),

          if (tag.technologies.any((t) => t.toLowerCase().contains('isodep'))) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.amberAccent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.amberAccent.withValues(alpha: 0.3)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, color: AppTheme.amberAccent, size: 20),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Smartcard / IsoDep (e-KTP): Chip terkunci hardware. Untuk akses pintu, clone hanya bisa menyalin UID ke kartu Magic CUID 7-Byte. Uji hasil salinan di Autogate Simulator.',
                      style: TextStyle(fontSize: 11, color: Colors.white70, height: 1.3),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 8),

          // Clone / Action Buttons
          Row(
            children: [
              if (onGateTest != null) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.amberAccent,
                      side: const BorderSide(color: AppTheme.amberAccent),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: const Icon(Icons.door_sliding, size: 18),
                    label: const Text('TEST GATE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    onPressed: onGateTest,
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.cyanAccent,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.copy_all, size: 18),
                  label: const Text('CLONE CARD', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  onPressed: onClone,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoSection(String title, List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppTheme.cyanAccent,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.darkCard,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.darkBorder),
            ),
            child: Column(children: children),
          ),
        ],
      ),
    );
  }

  Widget _buildRow(
    String label,
    String value, {
    bool isMonospace = false,
    bool copyable = false,
    BuildContext? context,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 13, color: Colors.white60)),
          const SizedBox(width: 8),
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    value,
                    style: TextStyle(
                      fontFamily: isMonospace ? 'monospace' : null,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isMonospace ? AppTheme.cyanAccent : Colors.white,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (copyable && context != null) ...[
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: value));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Copied: $value'),
                          duration: const Duration(seconds: 1),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    child: const Icon(Icons.copy, size: 14, color: Colors.white54),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
