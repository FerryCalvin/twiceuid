import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ndef_record/ndef_record.dart';
import '../../services/nfc_service.dart';
import '../theme.dart';

/// Screen allowing the user to construct custom NDEF records and flash them to blank tags.
class WriteCustomScreen extends StatefulWidget {
  const WriteCustomScreen({super.key});

  @override
  State<WriteCustomScreen> createState() => _WriteCustomScreenState();
}

class _WriteCustomScreenState extends State<WriteCustomScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final NfcService _nfcService = NfcService.instance;

  // Controllers
  final _urlController = TextEditingController(text: 'https://flutter.dev');
  final _textController = TextEditingController(text: 'RFID Tag Memo');
  final _wifiSsidController = TextEditingController(text: 'Office-WiFi');
  final _wifiPasswordController = TextEditingController(text: 'SecurePassword123');
  final _phoneController = TextEditingController(text: '+15551234567');

  String _wifiAuthType = 'WPA2';
  bool _resetCuidUid = false;
  bool _isWriting = false;
  String? _statusMessage;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _urlController.dispose();
    _textController.dispose();
    _wifiSsidController.dispose();
    _wifiPasswordController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  NdefMessage _buildCurrentNdefMessage() {
    switch (_tabController.index) {
      case 0: // URL
        final url = _urlController.text.trim();
        return NdefMessage(records: [NfcService.createUriRecord(url)]);
      case 1: // Text
        final text = _textController.text.trim();
        return NdefMessage(records: [NfcService.createTextRecord(text)]);
      case 2: // Wi-Fi
        final ssid = _wifiSsidController.text.trim();
        final pass = _wifiPasswordController.text.trim();
        // Wi-Fi Simple Configuration MIME record or URI
        final wifiUri = 'WIFI:S:$ssid;T:$_wifiAuthType;P:$pass;;';
        final uriRecord = NfcService.createUriRecord(wifiUri);
        return NdefMessage(records: [uriRecord]);
      case 3: // Phone
        final phone = _phoneController.text.trim();
        return NdefMessage(records: [NfcService.createUriRecord('tel:$phone')]);
      default:
        return NdefMessage(records: [NfcService.createTextRecord('NFC Data')]);
    }
  }

  void _startWriting() {
    final message = _buildCurrentNdefMessage();

    setState(() {
      _isWriting = true;
      _statusMessage = 'Hold tag near device to write payload (${message.byteLength} Bytes)...';
      _errorMessage = null;
    });

    _nfcService.writeNdef(
      message: message,
      onSuccess: () {
        if (!mounted) return;
        HapticFeedback.heavyImpact();
        setState(() {
          _isWriting = false;
          _statusMessage = 'Data written successfully to tag!';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Tag written successfully!'),
            backgroundColor: AppTheme.emeraldAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      },
      onError: (error) {
        if (!mounted) return;
        HapticFeedback.vibrate();
        setState(() {
          _isWriting = false;
          _errorMessage = error;
        });
      },
    );
  }

  void _startErasing() {
    setState(() {
      _isWriting = true;
      _statusMessage = 'Awaiting tag... Hold card firmly near NFC antenna to format & wipe all data...';
      _errorMessage = null;
    });

    _nfcService.eraseCard(
      resetCuidUid: _resetCuidUid,
      onSuccess: () {
        if (!mounted) return;
        HapticFeedback.heavyImpact();
        setState(() {
          _isWriting = false;
          _statusMessage = 'Card successfully formatted and wiped to clean factory state!';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Kartu berhasil dikosongkan (format pabrik)!'),
            backgroundColor: AppTheme.emeraldAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      },
      onError: (error) {
        if (!mounted) return;
        HapticFeedback.vibrate();
        setState(() {
          _isWriting = false;
          _errorMessage = error;
        });
      },
    );
  }

  void _simulateWrite() async {
    setState(() {
      _isWriting = true;
      _statusMessage = 'Simulating write session to NFC tag...';
      _errorMessage = null;
    });

    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;

    HapticFeedback.mediumImpact();
    setState(() {
      _isWriting = false;
      _statusMessage = 'Simulated write completed successfully!';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Simulated Tag Write Successful!'),
        backgroundColor: AppTheme.emeraldAccent,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _cancelWriting() {
    _nfcService.stopSession();
    setState(() {
      _isWriting = false;
      _statusMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('WRITE CUSTOM TAG'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppTheme.cyanAccent,
          labelColor: AppTheme.cyanAccent,
          unselectedLabelColor: Colors.white54,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: const [
            Tab(icon: Icon(Icons.link, size: 20), text: 'URL / Link'),
            Tab(icon: Icon(Icons.notes, size: 20), text: 'Plain Text'),
            Tab(icon: Icon(Icons.wifi, size: 20), text: 'Wi-Fi Config'),
            Tab(icon: Icon(Icons.phone, size: 20), text: 'Phone Call'),
            Tab(icon: Icon(Icons.cleaning_services, size: 20), text: 'Erase / Format'),
          ],
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 240,
              child: TabBarView(
                controller: _tabController,
                children: [
                  // Tab 0: URL
                  _buildUrlForm(),
                  // Tab 1: Text
                  _buildTextForm(),
                  // Tab 2: Wi-Fi
                  _buildWifiForm(),
                  // Tab 3: Phone
                  _buildPhoneForm(),
                  // Tab 4: Erase / Format
                  _buildEraseForm(),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Writing Status Box
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.darkCard,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _isWriting
                      ? AppTheme.cyanAccent
                      : _errorMessage != null
                          ? AppTheme.crimsonAccent
                          : AppTheme.darkBorder,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    _isWriting
                        ? Icons.sensors
                        : _errorMessage != null
                            ? Icons.error_outline
                            : Icons.check_circle_outline,
                    color: _isWriting
                        ? AppTheme.cyanAccent
                        : _errorMessage != null
                            ? AppTheme.crimsonAccent
                            : AppTheme.emeraldAccent,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _errorMessage ?? _statusMessage ?? (_tabController.index == 4 ? 'Pilih opsi reset di atas lalu tekan Format & Erase Card.' : 'Configure payload above and tap Write to Tag.'),
                      style: TextStyle(
                        fontSize: 13,
                        color: _errorMessage != null ? AppTheme.crimsonAccent : Colors.white70,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Action Button (Write or Erase)
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isWriting
                          ? AppTheme.crimsonAccent
                          : _tabController.index == 4
                              ? AppTheme.amberAccent
                              : AppTheme.cyanAccent,
                      foregroundColor: _isWriting ? Colors.white : Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    icon: Icon(_isWriting
                        ? Icons.cancel
                        : _tabController.index == 4
                            ? Icons.cleaning_services
                            : Icons.edit),
                    label: Text(
                      _isWriting
                          ? 'CANCEL OPERATION'
                          : _tabController.index == 4
                              ? 'FORMAT & ERASE CARD'
                              : 'WRITE TO TAG',
                      style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.5),
                    ),
                    onPressed: _isWriting
                        ? _cancelWriting
                        : _tabController.index == 4
                            ? _startErasing
                            : _startWriting,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 44),
              ),
              icon: const Icon(Icons.flash_on, size: 18),
              label: const Text('Simulate Tag Write (Test Mode)'),
              onPressed: _isWriting ? null : _simulateWrite,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUrlForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Target URL or Link', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        const SizedBox(height: 8),
        TextField(
          controller: _urlController,
          decoration: const InputDecoration(
            hintText: 'https://example.com',
            prefixIcon: Icon(Icons.language, color: AppTheme.cyanAccent),
          ),
          keyboardType: TextInputType.url,
        ),
        const SizedBox(height: 12),
        const Text(
          'Tapping the tag on any phone will immediately open this link in the web browser.',
          style: TextStyle(fontSize: 12, color: Colors.white54),
        ),
      ],
    );
  }

  Widget _buildTextForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Text Note / Data', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        const SizedBox(height: 8),
        TextField(
          controller: _textController,
          maxLines: 4,
          decoration: const InputDecoration(
            hintText: 'Enter text, notes, or credentials to store on tag...',
          ),
        ),
      ],
    );
  }

  Widget _buildWifiForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _wifiSsidController,
          decoration: const InputDecoration(
            labelText: 'Wi-Fi Network Name (SSID)',
            prefixIcon: Icon(Icons.wifi, color: AppTheme.cyanAccent),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _wifiPasswordController,
          decoration: const InputDecoration(
            labelText: 'Wi-Fi Password',
            prefixIcon: Icon(Icons.lock, color: AppTheme.cyanAccent),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const Text('Security: ', style: TextStyle(fontSize: 13, color: Colors.white70)),
            const SizedBox(width: 8),
            DropdownButton<String>(
              value: _wifiAuthType,
              dropdownColor: AppTheme.darkCard,
              items: ['WPA2', 'WPA', 'WEP', 'Open'].map((e) {
                return DropdownMenuItem(value: e, child: Text(e));
              }).toList(),
              onChanged: (v) {
                if (v != null) setState(() => _wifiAuthType = v);
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPhoneForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Phone Number', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        const SizedBox(height: 8),
        TextField(
          controller: _phoneController,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            hintText: '+1234567890',
            prefixIcon: Icon(Icons.phone, color: AppTheme.cyanAccent),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Scanning this tag prompts the recipient phone to call this number.',
          style: TextStyle(fontSize: 12, color: Colors.white54),
        ),
      ],
    );
  }

  Widget _buildEraseForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.cleaning_services, color: AppTheme.amberAccent, size: 20),
            SizedBox(width: 8),
            Text('FORMAT & ERASE CARD MEMORY', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.amberAccent)),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Mengosongkan seluruh memori kartu (Sektor 1-15 menjadi 0x00, membersihkan NDEF, dan mengembalikan kunci standar pabrik FF..FF).',
          style: TextStyle(fontSize: 12, color: Colors.white70, height: 1.4),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          decoration: BoxDecoration(
            color: AppTheme.darkCard,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppTheme.darkBorder),
          ),
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('Reset UID ke Default (Khusus CUID)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            subtitle: const Text('Jika kartu target adalah CUID, reset nomor UID ke 01:02:03:04', style: TextStyle(fontSize: 11, color: Colors.white54)),
            value: _resetCuidUid,
            activeColor: AppTheme.amberAccent,
            onChanged: (val) {
              setState(() {
                _resetCuidUid = val;
              });
            },
          ),
        ),
      ],
    );
  }
}
