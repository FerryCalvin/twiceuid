import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:nfc_manager/nfc_manager.dart';
import '../../services/nfc_service.dart';
import '../theme.dart';

/// Diagnostics & Hardware capabilities screen with comprehensive RFID/NFC technical reference guide.
class DiagnosticsScreen extends StatefulWidget {
  const DiagnosticsScreen({super.key});

  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends State<DiagnosticsScreen> {
  final NfcService _nfcService = NfcService.instance;
  NfcAvailability _availability = NfcAvailability.disabled;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _checkHardware();
  }

  Future<void> _checkHardware() async {
    setState(() => _isLoading = true);
    final status = await _nfcService.checkAvailability();
    if (mounted) {
      setState(() {
        _availability = status;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('DIAGNOSTICS & GUIDE'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, size: 20),
            onPressed: _checkHardware,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Section 1: Hardware Capabilities
          _buildSectionHeader('HARDWARE AUDIT'),
          _buildHardwareCard(),

          const SizedBox(height: 24),

          // Section 2: Frequency & RFID Technologies Cheat-Sheet
          _buildSectionHeader('RFID FREQUENCY CLASSIFICATIONS'),
          _buildFrequencyGuideCard(),

          const SizedBox(height: 24),

          // Section 3: Magic UID Card Guide
          _buildSectionHeader('MAGIC CARDS (UID CLONING GUIDE)'),
          _buildMagicUidGuideCard(),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: AppTheme.cyanAccent,
          letterSpacing: 1.0,
        ),
      ),
    );
  }

  Widget _buildHardwareCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            _buildAuditRow(
              'NFC Controller Status',
              _isLoading
                  ? 'Checking...'
                  : _availability == NfcAvailability.enabled
                      ? 'ACTIVE / ENABLED'
                      : _availability == NfcAvailability.disabled
                          ? 'DISABLED IN SETTINGS'
                          : 'UNSUPPORTED / EMULATED',
              _availability == NfcAvailability.enabled ? AppTheme.emeraldAccent : AppTheme.amberAccent,
              _availability == NfcAvailability.enabled ? Icons.check_circle : Icons.warning,
            ),
            const Divider(color: AppTheme.darkBorder, height: 20),
            _buildAuditRow(
              'Reader / Writer Mode',
              'Supported (ISO 14443, 15693, 18092)',
              AppTheme.cyanAccent,
              Icons.radio,
            ),
            const Divider(color: AppTheme.darkBorder, height: 20),
            _buildAuditRow(
              'Host Card Emulation (HCE)',
              defaultTargetPlatform == TargetPlatform.android ? 'Supported (Android NFC-A)' : 'Restricted (Apple Pay only on iOS)',
              AppTheme.purpleAccent,
              Icons.contactless,
            ),
            const Divider(color: AppTheme.darkBorder, height: 20),
            _buildAuditRow(
              'Operating Platform',
              defaultTargetPlatform.name.toUpperCase(),
              Colors.white70,
              Icons.phone_android,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAuditRow(String label, String value, Color color, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 13, color: Colors.white70)),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: color),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFrequencyGuideCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildFreqItem(
              freq: '13.56 MHz (High Frequency / NFC)',
              support: 'Direct Smartphone Support (Full Read / Write)',
              color: AppTheme.emeraldAccent,
              standards: 'ISO 14443 Type A/B, ISO 15693, FeliCa, MIFARE Classic, NTAG213/215/216',
              useCases: 'Transit cards, hotel keys, Amiibo figures, modern access badges, contactless payments.',
            ),
            const Divider(color: AppTheme.darkBorder, height: 24),
            _buildFreqItem(
              freq: '125 kHz (Low Frequency / LF)',
              support: 'Requires External Hardware (Proxmark3 / Chameleon)',
              color: AppTheme.amberAccent,
              standards: 'EM4100, EM4200, T5577, HID ProxCard II, Indala',
              useCases: 'Older parking gates, simple apartment key fobs, pet microchips. Cannot be read directly by smartphone NFC coils.',
            ),
            const Divider(color: AppTheme.darkBorder, height: 24),
            _buildFreqItem(
              freq: '860 - 960 MHz (Ultra High Frequency / UHF)',
              support: 'Requires UHF Reader (Long-Range 3m - 12m)',
              color: AppTheme.purpleAccent,
              standards: 'EPC Gen2, ISO 18000-6C',
              useCases: 'Highway automated toll tags, supply chain pallets, race timing bibs.',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFreqItem({
    required String freq,
    required String support,
    required Color color,
    required String standards,
    required String useCases,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                freq,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: color),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(support, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white)),
        const SizedBox(height: 6),
        Text('Standards: $standards', style: const TextStyle(fontSize: 12, color: Colors.white60)),
        const SizedBox(height: 2),
        Text('Typical Uses: $useCases', style: const TextStyle(fontSize: 12, color: Colors.white38)),
      ],
    );
  }

  Widget _buildMagicUidGuideCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Why UID Cloning Requires Magic Tags:',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white),
            ),
            const SizedBox(height: 8),
            const Text(
              'On legitimate smart cards (e.g. standard MIFARE 1K), Sector 0 Block 0 is permanently locked at the factory during silicon manufacturing. To clone a card that has the identical UID (Unique Identifier), you must write to a Magic Card:',
              style: TextStyle(fontSize: 12, color: Colors.white70, height: 1.4),
            ),
            const SizedBox(height: 12),
            _buildMagicTagRow('CUID (Generation 2)', 'Direct write to Block 0 via standard phone NFC writers. Bypasses modern anti-clone turnstiles.'),
            const SizedBox(height: 8),
            _buildMagicTagRow('Gen 1a (UID Tag)', 'Uses backdoor commands (0x40/0x43). Usually requires Proxmark3 / ACR122U to unlock.'),
            const SizedBox(height: 8),
            _buildMagicTagRow('FUID / UFUID', 'Block 0 can be written once, then permanently locked to act like an authentic factory tag.'),
          ],
        ),
      ),
    );
  }

  Widget _buildMagicTagRow(String type, String desc) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF090D13),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.darkBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(type, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppTheme.cyanAccent)),
          const SizedBox(height: 2),
          Text(desc, style: const TextStyle(fontSize: 11, color: Colors.white60)),
        ],
      ),
    );
  }
}
