import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/gate_verification_model.dart';
import '../../models/rfid_tag_model.dart';
import '../../services/nfc_service.dart';
import '../../services/tag_storage_service.dart';
import '../theme.dart';

/// Screen simulating an access control autogate / turnstile to verify cloned cards before testing on live gates.
class GateSimulatorScreen extends StatefulWidget {
  final RfidTagModel? preselectedMasterTag;

  const GateSimulatorScreen({super.key, this.preselectedMasterTag});

  @override
  State<GateSimulatorScreen> createState() => _GateSimulatorScreenState();
}

class _GateSimulatorScreenState extends State<GateSimulatorScreen>
    with SingleTickerProviderStateMixin {
  final NfcService _nfcService = NfcService.instance;
  final TagStorageService _storageService = TagStorageService.instance;

  RfidTagModel? _masterTag;
  GateMatchMode _matchMode = GateMatchMode.uidOnly;
  bool _autoRearm = true;

  bool _isListening = false;
  bool _isScanningMaster = false;
  GateAccessAttempt? _latestAttempt;

  // Animation controller for the gate barrier arm
  late AnimationController _barrierAnimationController;
  late Animation<double> _barrierAngleAnimation;

  Timer? _rearmTimer;
  final List<GateAccessAttempt> _accessLogs = [];

  @override
  void initState() {
    super.initState();
    _masterTag = widget.preselectedMasterTag;
    if (_masterTag == null) {
      final tags = _storageService.getTags();
      if (tags.isNotEmpty) {
        _masterTag = tags.first;
      }
    }

    _barrierAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    _barrierAngleAnimation = Tween<double>(begin: 0.0, end: -0.5 * 3.14159).animate(
      CurvedAnimation(
        parent: _barrierAnimationController,
        curve: Curves.easeOutBack,
      ),
    );
  }

  @override
  void dispose() {
    _rearmTimer?.cancel();
    _barrierAnimationController.dispose();
    if (_isListening || _isScanningMaster) {
      _nfcService.stopSession();
    }
    super.dispose();
  }

  // --- NFC Actions ---

  /// Arms the phone NFC to act as an Autogate Reader, listening for the cloned/test card tap.
  void _startGateListener() {
    if (_masterTag == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilih atau daftarkan kartu asli terlebih dahulu.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    _rearmTimer?.cancel();
    setState(() {
      _isListening = true;
      _isScanningMaster = false;
    });

    _nfcService.startTagScan(
      onTagScanned: (testTag) {
        if (!mounted) return;
        _evaluateTappedCard(testTag);
      },
      onError: (error) {
        if (!mounted) return;
        setState(() {
          _isListening = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('NFC Reader Error: $error'),
            backgroundColor: AppTheme.crimsonAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      },
    );
  }

  void _stopGateListener() {
    _rearmTimer?.cancel();
    _nfcService.stopSession();
    setState(() {
      _isListening = false;
      _isScanningMaster = false;
    });
  }

  /// Scans an original card via NFC to set it as the master reference.
  void _scanMasterCard() {
    _stopGateListener();
    setState(() {
      _isScanningMaster = true;
    });

    _nfcService.startTagScan(
      onTagScanned: (tag) async {
        if (!mounted) return;
        HapticFeedback.mediumImpact();
        await _storageService.saveTag(tag);
        if (!mounted) return;
        setState(() {
          _masterTag = tag;
          _isScanningMaster = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Kartu acuan berhasil didaftarkan: ${tag.id}'),
            backgroundColor: AppTheme.emeraldAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      },
      onError: (error) {
        if (!mounted) return;
        setState(() {
          _isScanningMaster = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal scan kartu acuan: $error'),
            backgroundColor: AppTheme.crimsonAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      },
    );
  }

  /// Evaluates the scanned card against the enrolled master card.
  void _evaluateTappedCard(RfidTagModel testTag) {
    if (_masterTag == null) return;

    final attempt = GateVerifier.evaluate(
      masterTag: _masterTag!,
      testTag: testTag,
      mode: _matchMode,
    );

    setState(() {
      _latestAttempt = attempt;
      _accessLogs.insert(0, attempt);
      _isListening = false;
    });

    if (attempt.isGranted) {
      HapticFeedback.heavyImpact();
      _barrierAnimationController.forward();
    } else {
      HapticFeedback.vibrate();
      _barrierAnimationController.reverse();
    }

    // Auto re-arm gate after delay if enabled
    if (_autoRearm) {
      _rearmTimer?.cancel();
      _rearmTimer = Timer(const Duration(seconds: 4), () {
        if (mounted) {
          _barrierAnimationController.reverse();
          setState(() {
            // Keep latest attempt for inspection, but re-arm listener
          });
          _startGateListener();
        }
      });
    }
  }

  // --- Simulation Helpers ---

  void _simulateMatchTap() {
    if (_masterTag == null) return;
    // Create an identical clone
    final clonedTag = RfidTagModel(
      id: _masterTag!.id,
      rawUid: _masterTag!.rawUid,
      name: 'Cloned Card (Test Subject)',
      scannedAt: DateTime.now(),
      cardType: _masterTag!.cardType,
      standard: _masterTag!.standard,
      frequency: _masterTag!.frequency,
      technologies: List.from(_masterTag!.technologies),
      memorySize: _masterTag!.memorySize,
      isWritable: true,
      ndefRecords: List.from(_masterTag!.ndefRecords),
      sectorData: Map.from(_masterTag!.sectorData),
    );
    _evaluateTappedCard(clonedTag);
  }

  void _simulateMismatchTap() {
    if (_masterTag == null) return;
    // Create a mismatch card (e.g. standard 4-byte MIFARE Classic card)
    final mismatchTag = RfidTagModel(
      id: '53:8D:1C:2B',
      rawUid: '538D1C2B',
      name: 'Unprogrammed Blank Tag',
      scannedAt: DateTime.now(),
      cardType: 'MIFARE Classic 1K',
      standard: 'ISO/IEC 14443-3 Type A',
      frequency: '13.56 MHz (HF)',
      technologies: const ['android.nfc.tech.NfcA', 'android.nfc.tech.MifareClassic'],
      memorySize: 1024,
      isWritable: true,
    );
    _evaluateTappedCard(mismatchTag);
  }

  void _useEktpPreset() {
    setState(() {
      _masterTag = RfidTagModel(
        id: '0E:47:4B:02:45:C6:5F',
        rawUid: '0E474B0245C65F',
        name: 'Preset e-KTP Asli',
        scannedAt: DateTime.now(),
        cardType: 'ISO-DEP (MIFARE DESFire / e-KTP)',
        standard: 'ISO/IEC 14443-4',
        frequency: '13.56 MHz (HF)',
        technologies: const ['android.nfc.tech.IsoDep', 'android.nfc.tech.NfcA'],
        memorySize: 8192,
        isWritable: false,
      );
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Preset e-KTP (UID: 0E:47:4B:02:45:C6:5F) dipasang sebagai acuan gerbang.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showTagPickerSheet() {
    final tags = _storageService.getTags();
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        if (tags.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(32.0),
            child: Text(
              'Belum ada kartu tersimpan di perpustakaan. Scan kartu asli terlebih dahulu.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70),
            ),
          );
        }

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 20, 20, 12),
                child: Text(
                  'PILIH KARTU ACUAN DARI LIBRARY',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                    color: AppTheme.cyanAccent,
                  ),
                ),
              ),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: tags.length,
                  separatorBuilder: (context, index) => const Divider(color: AppTheme.darkBorder, height: 1),
                  itemBuilder: (context, index) {
                    final t = tags[index];
                    final isSelected = t.id == _masterTag?.id;
                    return ListTile(
                      leading: Icon(
                        isSelected ? Icons.check_circle : Icons.credit_card,
                        color: isSelected ? AppTheme.emeraldAccent : AppTheme.cyanAccent,
                      ),
                      title: Text(
                        t.name.isNotEmpty ? t.name : t.cardType,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        'UID: ${t.id} • ${t.standard}',
                        style: const TextStyle(fontSize: 12, color: Colors.white54),
                      ),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.darkCard,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppTheme.darkBorder),
                        ),
                        child: Text(
                          '${t.rawUid.length ~/ 2}B',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                      onTap: () {
                        setState(() {
                          _masterTag = t;
                        });
                        Navigator.pop(context);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AUTOGATE SIMULATOR'),
        actions: [
          IconButton(
            icon: const Icon(Icons.bookmark_border),
            tooltip: 'Pilih dari Library',
            onPressed: _showTagPickerSheet,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // 1. Terminal Visual (Autogate Barrier)
          _buildAutogateTerminalVisual(),

          const SizedBox(height: 16),

          // 2. Enrolled Master Reference Card
          _buildMasterReferenceCard(),

          const SizedBox(height: 16),

          // 3. Autogate Settings & Security Level
          _buildGateSettingsCard(),

          const SizedBox(height: 16),

          // 4. Action Buttons (Listener & Emulator Testing)
          _buildActionControls(),

          const SizedBox(height: 16),

          // 5. Latest Verification Report (Deep Diff)
          if (_latestAttempt != null) ...[
            _buildVerificationDetailCard(_latestAttempt!),
            const SizedBox(height: 16),
          ],

          // 6. Access Audit Log
          _buildAccessLogSection(),
        ],
      ),
    );
  }

  // --- UI Components ---

  /// High-tech visual representation of the Autogate Terminal & Barrier
  Widget _buildAutogateTerminalVisual() {
    final isGranted = _latestAttempt?.isGranted == true;
    final isDenied = _latestAttempt != null && !_latestAttempt!.isGranted;

    Color statusColor;
    String statusTitle;
    String statusSubtitle;
    IconData statusIcon;

    if (_isScanningMaster) {
      statusColor = AppTheme.amberAccent;
      statusTitle = 'MODE PENDAFTARAN KARTU';
      statusSubtitle = 'Tempelkan kartu akses asli Anda sekarang...';
      statusIcon = Icons.sensors;
    } else if (_isListening) {
      statusColor = AppTheme.cyanAccent;
      statusTitle = 'AUTOGATE READY & ARMED';
      statusSubtitle = 'Tempelkan kartu hasil clone untuk pengujian...';
      statusIcon = Icons.contactless;
    } else if (isGranted) {
      statusColor = AppTheme.emeraldAccent;
      statusTitle = 'ACCESS GRANTED • GERBANG TERBUKA';
      statusSubtitle = 'Kloning sukses! UID & profil identik dengan kartu asli.';
      statusIcon = Icons.lock_open;
    } else if (isDenied) {
      statusColor = AppTheme.crimsonAccent;
      statusTitle = 'ACCESS DENIED • GERBANG TERKUNCI';
      statusSubtitle = _latestAttempt?.reason ?? 'Kartu tidak cocok dengan acuan.';
      statusIcon = Icons.lock;
    } else {
      statusColor = Colors.white54;
      statusTitle = 'STANDBY • GERBANG SIAP';
      statusSubtitle = 'Tekan "Start Gate Reader" untuk mulai menguji.';
      statusIcon = Icons.door_sliding;
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.darkCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: statusColor.withValues(alpha: 0.5),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: statusColor.withValues(alpha: 0.15),
            blurRadius: 16,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        children: [
          // Gate Status Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: statusColor,
                          blurRadius: 6,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'TERMINAL GATE #01',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                      letterSpacing: 1.2,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  _matchMode == GateMatchMode.uidOnly
                      ? 'MODE: UID ONLY'
                      : _matchMode == GateMatchMode.uidAndTech
                          ? 'MODE: STRICT PROTOCOL'
                          : 'MODE: FULL DATA',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // Barrier Gate Visual Graphic
          SizedBox(
            height: 120,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Left Gate Pillar
                Container(
                  width: 32,
                  height: 90,
                  decoration: BoxDecoration(
                    color: AppTheme.darkSurface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.darkBorder),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: statusColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const Icon(Icons.nfc, size: 16, color: Colors.white38),
                    ],
                  ),
                ),

                const SizedBox(width: 8),

                // Animated Barrier Arm
                Expanded(
                  child: Center(
                    child: AnimatedBuilder(
                      animation: _barrierAngleAnimation,
                      builder: (context, child) {
                        return Transform.rotate(
                          angle: _barrierAngleAnimation.value,
                          alignment: Alignment.centerLeft,
                          child: Container(
                            height: 14,
                            decoration: BoxDecoration(
                              color: statusColor,
                              borderRadius: BorderRadius.circular(6),
                              boxShadow: [
                                BoxShadow(
                                  color: statusColor.withValues(alpha: 0.4),
                                  blurRadius: 8,
                                ),
                              ],
                              gradient: LinearGradient(
                                colors: [
                                  statusColor,
                                  Colors.black87,
                                  statusColor,
                                  Colors.black87,
                                  statusColor,
                                ],
                                stops: const [0.0, 0.25, 0.5, 0.75, 1.0],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                // Right Gate Pillar
                Container(
                  width: 32,
                  height: 90,
                  decoration: BoxDecoration(
                    color: AppTheme.darkSurface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.darkBorder),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Icon(statusIcon, size: 16, color: statusColor),
                      const Icon(Icons.sensors, size: 16, color: Colors.white38),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Status LCD Display
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: statusColor.withValues(alpha: 0.4)),
            ),
            child: Column(
              children: [
                Text(
                  statusTitle,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                    letterSpacing: 0.8,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  statusSubtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.white70,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Card displaying the enrolled master access credential
  Widget _buildMasterReferenceCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.darkCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.darkBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.vpn_key, size: 18, color: AppTheme.amberAccent),
                  SizedBox(width: 8),
                  Text(
                    'KARTU ACUAN ASLI (MASTER CREDENTIAL)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.amberAccent,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, size: 18, color: Colors.white70),
                onSelected: (value) {
                  if (value == 'scan') _scanMasterCard();
                  if (value == 'library') _showTagPickerSheet();
                  if (value == 'ektp') _useEktpPreset();
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'scan',
                    child: Row(
                      children: [
                        Icon(Icons.sensors, size: 18, color: AppTheme.cyanAccent),
                        SizedBox(width: 10),
                        Text('Scan Kartu Fisik Asli'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'library',
                    child: Row(
                      children: [
                        Icon(Icons.folder, size: 18, color: AppTheme.purpleAccent),
                        SizedBox(width: 10),
                        Text('Pilih dari Library'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'ektp',
                    child: Row(
                      children: [
                        Icon(Icons.badge, size: 18, color: AppTheme.emeraldAccent),
                        SizedBox(width: 10),
                        Text('Pakai Preset e-KTP'),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 12),

          if (_masterTag == null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.darkSurface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.darkBorder),
              ),
              child: Column(
                children: [
                  const Icon(Icons.credit_card_off, size: 36, color: Colors.white38),
                  const SizedBox(height: 8),
                  const Text(
                    'Belum ada kartu acuan yang didaftarkan.',
                    style: TextStyle(fontSize: 13, color: Colors.white70),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.sensors, size: 16),
                        label: const Text('Scan Asli'),
                        onPressed: _scanMasterCard,
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.folder_open, size: 16),
                        label: const Text('Dari Library'),
                        onPressed: _showTagPickerSheet,
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.badge, size: 16),
                        label: const Text('Preset e-KTP'),
                        onPressed: _useEktpPreset,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.darkSurface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.darkBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          _masterTag!.name.isNotEmpty ? _masterTag!.name : _masterTag!.cardType,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppTheme.amberAccent.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppTheme.amberAccent.withValues(alpha: 0.3)),
                        ),
                        child: Text(
                          '${_masterTag!.rawUid.length ~/ 2}-BYTE UID',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.amberAccent,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text(
                        'TARGET UID: ',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white60,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          _masterTag!.id,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.cyanAccent,
                          ),
                        ),
                      ),
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        icon: const Icon(Icons.copy, size: 14, color: Colors.white54),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: _masterTag!.id));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('UID kartu acuan disalin.'),
                              duration: Duration(seconds: 1),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Tipe: ${_masterTag!.cardType} • Protokol: ${_masterTag!.technologies.map((t) => t.split('.').last).join(', ')}',
                    style: const TextStyle(fontSize: 11, color: Colors.white54),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Settings for match strictness and auto-rearm
  Widget _buildGateSettingsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.darkCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.darkBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.tune, size: 18, color: AppTheme.cyanAccent),
              SizedBox(width: 8),
              Text(
                'ATURAN VERIFIKASI GERBANG (GATE RULE)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.cyanAccent,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SegmentedButton<GateMatchMode>(
            segments: const [
              ButtonSegment(
                value: GateMatchMode.uidOnly,
                label: Text('UID Saja'),
                icon: Icon(Icons.fingerprint, size: 16),
              ),
              ButtonSegment(
                value: GateMatchMode.uidAndTech,
                label: Text('UID + Protokol'),
                icon: Icon(Icons.verified, size: 16),
              ),
              ButtonSegment(
                value: GateMatchMode.fullData,
                label: Text('Full Data'),
                icon: Icon(Icons.data_object, size: 16),
              ),
            ],
            selected: {_matchMode},
            onSelectionChanged: (newSelection) {
              setState(() {
                _matchMode = newSelection.first;
              });
            },
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _matchMode == GateMatchMode.uidOnly
                ? 'ℹ️ Standar Pintu Apartemen/Kantor: Hanya memeriksa nomor UID kartu.'
                : _matchMode == GateMatchMode.uidAndTech
                    ? 'ℹ️ Pintu Menengah: Memeriksa kesamaan UID dan kesesuaian protokol chip NFC.'
                    : 'ℹ️ Keamanan Tinggi: Memeriksa UID, protokol, serta seluruh blok sektor data / NDEF.',
            style: const TextStyle(fontSize: 11, color: Colors.white60),
          ),
          const Divider(color: AppTheme.darkBorder, height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Auto Re-arm Gerbang',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    'Otomatis kunci kembali gerbang setelah 4 detik',
                    style: TextStyle(fontSize: 11, color: Colors.white54),
                  ),
                ],
              ),
              Switch(
                value: _autoRearm,
                activeThumbColor: AppTheme.cyanAccent,
                onChanged: (val) {
                  setState(() => _autoRearm = val);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Action buttons to start listener or simulate card taps
  Widget _buildActionControls() {
    return Column(
      children: [
        // Primary NFC Listener Button
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: _isListening ? AppTheme.crimsonAccent : AppTheme.cyanAccent,
              foregroundColor: Colors.black,
            ),
            icon: Icon(_isListening ? Icons.stop_circle : Icons.sensors),
            label: Text(
              _isListening ? 'HENTIKAN GATE READER' : 'START GATE READER (SCAN HASIL CLONE)',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            onPressed: () {
              if (_isListening) {
                _stopGateListener();
              } else {
                _startGateListener();
              }
            },
          ),
        ),

        const SizedBox(height: 10),

        // Testing Simulation Shortcuts
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.emeraldAccent,
                  side: const BorderSide(color: AppTheme.emeraldAccent),
                ),
                icon: const Icon(Icons.check_circle_outline, size: 16),
                label: const Text(
                  'Tes Cocok (Pass)',
                  style: TextStyle(fontSize: 12),
                ),
                onPressed: _masterTag != null ? _simulateMatchTap : null,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.crimsonAccent,
                  side: const BorderSide(color: AppTheme.crimsonAccent),
                ),
                icon: const Icon(Icons.cancel_outlined, size: 16),
                label: const Text(
                  'Tes Salah (Fail)',
                  style: TextStyle(fontSize: 12),
                ),
                onPressed: _masterTag != null ? _simulateMismatchTap : null,
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Deep difference and verification report for the latest tap attempt
  Widget _buildVerificationDetailCard(GateAccessAttempt attempt) {
    final isGranted = attempt.isGranted;
    final color = isGranted ? AppTheme.emeraldAccent : AppTheme.crimsonAccent;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.darkCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    isGranted ? Icons.verified : Icons.error_outline,
                    color: color,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isGranted ? 'HASIL: LOLOS UJI GERBANG' : 'HASIL: GAGAL UJI GERBANG',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: color,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
              Text(
                '${attempt.timestamp.hour.toString().padLeft(2, '0')}:${attempt.timestamp.minute.toString().padLeft(2, '0')}:${attempt.timestamp.second.toString().padLeft(2, '0')}',
                style: const TextStyle(fontSize: 12, color: Colors.white54),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Verdict description
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: color.withValues(alpha: 0.3)),
            ),
            child: Text(
              isGranted
                  ? 'Kartu hasil clone memiliki UID yang 100% sama dengan kartu asli. Autogate fisik akan mendeteksi kartu ini sebagai kartu resmi yang berwenang.'
                  : 'Kartu hasil clone DITOLAK oleh simulasi gerbang. ${attempt.reason}',
              style: TextStyle(fontSize: 12, color: color, height: 1.4),
            ),
          ),

          const SizedBox(height: 12),

          const Text(
            'RINCIAN KOMPARASI SPESIFIKASI:',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: Colors.white70,
              letterSpacing: 0.8,
            ),
          ),

          const SizedBox(height: 8),

          // Diff lines
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppTheme.darkBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: attempt.diffDetails.map((line) {
                final isPositive = line.startsWith('✓');
                final isWarning = line.startsWith('⚠️');
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3.0),
                  child: Text(
                    line,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: isPositive
                          ? AppTheme.emeraldAccent
                          : isWarning
                              ? AppTheme.crimsonAccent
                              : Colors.white70,
                      fontWeight: (isPositive || isWarning) ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 14),

          // Threat Assessment & Simulation Reliability
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.darkSurface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: attempt.confidencePercent >= 80
                    ? AppTheme.emeraldAccent.withValues(alpha: 0.3)
                    : AppTheme.amberAccent.withValues(alpha: 0.4),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.security,
                          size: 16,
                          color: attempt.confidencePercent >= 80
                              ? AppTheme.emeraldAccent
                              : AppTheme.amberAccent,
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          'AUDIT KEAMANAN GERBANG (REAL-WORLD)',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: (attempt.confidencePercent >= 80
                                ? AppTheme.emeraldAccent
                                : AppTheme.amberAccent)
                            .withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'KEANDALAN: ${attempt.confidencePercent}%',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: attempt.confidencePercent >= 80
                              ? AppTheme.emeraldAccent
                              : AppTheme.amberAccent,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  attempt.securityThreatAssessment,
                  style: const TextStyle(fontSize: 11, color: Colors.white70, height: 1.35),
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.memory, size: 14, color: AppTheme.cyanAccent),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Saran: ${attempt.hardwareRecommendation}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.cyanAccent,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Live access log of recent gate tap attempts
  Widget _buildAccessLogSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.darkCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.darkBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.history, size: 18, color: Colors.white70),
                  SizedBox(width: 8),
                  Text(
                    'LOG AKTIVITAS GERBANG (AUDIT TRAIL)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.white70,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
              if (_accessLogs.isNotEmpty)
                TextButton(
                  onPressed: () {
                    setState(() {
                      _accessLogs.clear();
                      _latestAttempt = null;
                    });
                  },
                  child: const Text('Hapus Log', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),

          const SizedBox(height: 8),

          if (_accessLogs.isEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16.0),
              child: Center(
                child: Text(
                  'Belum ada aktivitas tap kartu.',
                  style: TextStyle(fontSize: 12, color: Colors.white38),
                ),
              ),
            ),
          ] else ...[
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _accessLogs.length > 5 ? 5 : _accessLogs.length,
              separatorBuilder: (context, index) => const Divider(color: AppTheme.darkBorder, height: 1),
              itemBuilder: (context, index) {
                final log = _accessLogs[index];
                final color = log.isGranted ? AppTheme.emeraldAccent : AppTheme.crimsonAccent;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    log.isGranted ? Icons.check_circle : Icons.cancel,
                    color: color,
                    size: 20,
                  ),
                  title: Text(
                    log.scannedUid,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    '${log.cardType} • ${log.reason}',
                    style: const TextStyle(fontSize: 11, color: Colors.white54),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Text(
                    '${log.timestamp.hour.toString().padLeft(2, '0')}:${log.timestamp.minute.toString().padLeft(2, '0')}:${log.timestamp.second.toString().padLeft(2, '0')}',
                    style: const TextStyle(fontSize: 11, color: Colors.white38),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
