import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/rfid_tag_model.dart';
import '../../services/nfc_service.dart';
import '../../services/tag_storage_service.dart';
import '../theme.dart';
import '../widgets/tag_card_tile.dart';

/// Screen managing card duplication and writing to writable/magic target tags.
class CloneScreen extends StatefulWidget {
  final RfidTagModel? preselectedSourceTag;

  const CloneScreen({super.key, this.preselectedSourceTag});

  @override
  State<CloneScreen> createState() => _CloneScreenState();
}

class _CloneScreenState extends State<CloneScreen> {
  final NfcService _nfcService = NfcService.instance;
  final TagStorageService _storageService = TagStorageService.instance;

  RfidTagModel? _sourceTag;
  bool _isCloning = false;
  String? _statusMessage;
  bool _isSuccess = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _sourceTag = widget.preselectedSourceTag;
    if (_sourceTag == null) {
      final tags = _storageService.getTags();
      if (tags.isNotEmpty) {
        _sourceTag = tags.first;
      }
    }
  }

  void _startCloning() {
    if (_sourceTag == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a source card to clone.')),
      );
      return;
    }

    setState(() {
      _isCloning = true;
      _statusMessage = 'Awaiting target tag... Hold blank or writable card near device.';
      _isSuccess = false;
      _errorMessage = null;
    });

    _nfcService.cloneToTarget(
      sourceTag: _sourceTag!,
      onSuccess: () async {
        if (!mounted) return;
        HapticFeedback.heavyImpact();
        await _storageService.incrementCloneCount(_sourceTag!.id);
        setState(() {
          _isCloning = false;
          _isSuccess = true;
          _statusMessage = 'Card cloned successfully!';
        });
      },
      onError: (error) {
        if (!mounted) return;
        HapticFeedback.vibrate();
        setState(() {
          _isCloning = false;
          _isSuccess = false;
          _errorMessage = error;
        });
      },
    );
  }

  void _simulateSuccessfulClone() async {
    if (_sourceTag == null) return;
    setState(() {
      _isCloning = true;
      _statusMessage = 'Simulating write session to target tag...';
      _errorMessage = null;
    });

    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;

    await _storageService.incrementCloneCount(_sourceTag!.id);
    HapticFeedback.mediumImpact();
    setState(() {
      _isCloning = false;
      _isSuccess = true;
      _statusMessage = 'Simulated clone successful! Data written to target memory.';
    });
  }

  void _startErasingTarget() {
    setState(() {
      _isCloning = true;
      _statusMessage = 'Awaiting target tag... Hold card firmly near NFC antenna to format & wipe all data...';
      _isSuccess = false;
      _errorMessage = null;
    });

    _nfcService.eraseCard(
      resetCuidUid: true,
      onSuccess: () {
        if (!mounted) return;
        HapticFeedback.heavyImpact();
        setState(() {
          _isCloning = false;
          _isSuccess = true;
          _statusMessage = 'Target card successfully formatted and wiped clean!';
        });
      },
      onError: (error) {
        if (!mounted) return;
        HapticFeedback.vibrate();
        setState(() {
          _isCloning = false;
          _isSuccess = false;
          _errorMessage = error;
        });
      },
    );
  }

  void _cancelCloning() {
    _nfcService.stopSession();
    setState(() {
      _isCloning = false;
      _statusMessage = null;
    });
  }

  void _selectSourceTag() {
    final tags = _storageService.getTags();
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(16.0),
              child: Text(
                'SELECT SOURCE CARD TO CLONE',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.cyanAccent,
                  letterSpacing: 1.0,
                ),
              ),
            ),
            const Divider(color: AppTheme.darkBorder, height: 1),
            Expanded(
              child: tags.isEmpty
                  ? const Center(
                      child: Text(
                        'No saved cards in library.\nScan a card first!',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white54),
                      ),
                    )
                  : ListView.builder(
                      itemCount: tags.length,
                      itemBuilder: (context, index) {
                        final tag = tags[index];
                        return TagCardTile(
                          tag: tag,
                          onTap: () {
                            setState(() {
                              _sourceTag = tag;
                              _isSuccess = false;
                              _errorMessage = null;
                            });
                            Navigator.pop(context);
                          },
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('RFID / NFC CLONER'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Step 1: Source Tag Selection
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  '1. SOURCE CARD (ORIGINAL)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.cyanAccent,
                    letterSpacing: 1.0,
                  ),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.swap_horiz, size: 16),
                  label: const Text('Change Source'),
                  onPressed: _isCloning ? null : _selectSourceTag,
                ),
              ],
            ),
            const SizedBox(height: 8),

            if (_sourceTag != null)
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.cyanAccent.withValues(alpha: 0.5)),
                ),
                child: TagCardTile(
                  tag: _sourceTag!,
                  onTap: _selectSourceTag,
                ),
              )
            else
              InkWell(
                onTap: _selectSourceTag,
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  height: 100,
                  decoration: BoxDecoration(
                    color: AppTheme.darkCard,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.darkBorder, style: BorderStyle.solid),
                  ),
                  child: const Center(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_circle_outline, color: AppTheme.cyanAccent),
                        SizedBox(width: 8),
                        Text('Select Card from Library', style: TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ),
                ),
              ),

            const SizedBox(height: 28),

            // Step 2: Target Card Writing Process
            const Text(
              '2. TARGET CARD (BLANK / WRITABLE)',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppTheme.cyanAccent,
                letterSpacing: 1.0,
              ),
            ),
            const SizedBox(height: 12),

            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppTheme.darkCard,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _isSuccess
                      ? AppTheme.emeraldAccent
                      : _errorMessage != null
                          ? AppTheme.crimsonAccent
                          : AppTheme.darkBorder,
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    _isSuccess
                        ? Icons.check_circle_outline
                        : _isCloning
                            ? Icons.sensors
                            : Icons.file_download,
                    size: 48,
                    color: _isSuccess
                        ? AppTheme.emeraldAccent
                        : _isCloning
                            ? AppTheme.cyanAccent
                            : Colors.white38,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _isSuccess
                        ? 'CLONING SUCCESSFUL'
                        : _isCloning
                            ? 'AWAITING TARGET TAG'
                            : 'READY TO CLONE',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _isSuccess
                          ? AppTheme.emeraldAccent
                          : _isCloning
                              ? AppTheme.cyanAccent
                              : Colors.white,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _statusMessage ??
                        'Place a blank NDEF tag, NTAG215, or Magic UID (CUID) card onto the back of your phone.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, color: Colors.white60, height: 1.4),
                  ),
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, color: AppTheme.crimsonAccent),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Primary Clone Action Button
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isCloning ? AppTheme.crimsonAccent : AppTheme.cyanAccent,
                      foregroundColor: _isCloning ? Colors.white : Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    icon: Icon(_isCloning ? Icons.cancel : Icons.copy_all),
                    label: Text(
                      _isCloning ? 'CANCEL CLONING' : 'CLONE TO TARGET CARD',
                      style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.5),
                    ),
                    onPressed: _isCloning ? _cancelCloning : _startCloning,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 44),
                foregroundColor: AppTheme.amberAccent,
                side: BorderSide(color: AppTheme.amberAccent.withValues(alpha: 0.5)),
              ),
              icon: const Icon(Icons.cleaning_services, size: 18),
              label: const Text('Format / Wipe Target Card (Eraser)'),
              onPressed: _isCloning ? null : _startErasingTarget,
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 44),
              ),
              icon: const Icon(Icons.flash_on, size: 18),
              label: const Text('Simulate Clone (Test Environment)'),
              onPressed: _isCloning ? null : _simulateSuccessfulClone,
            ),

            const SizedBox(height: 32),

            // Magic UID Technical Notice Banner
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.amberAccent.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.amberAccent.withValues(alpha: 0.3)),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline, color: AppTheme.amberAccent, size: 18),
                      SizedBox(width: 8),
                      Text(
                        'HARDWARE CLONING NOTE',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.amberAccent,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 8),
                  Text(
                    '• Standard retail NFC tags have factory-locked UIDs in Sector 0 Block 0 and cannot overwrite the UID number.\n'
                    '• To clone hardware access cards with identical UID numbers, use CUID / FUID / Gen2 Magic UID cards that allow writing to Block 0.\n'
                    '• NDEF records, text, and URLs can be duplicated to any writable NFC sticker or tag without restriction.',
                    style: TextStyle(fontSize: 12, color: Colors.white70, height: 1.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
