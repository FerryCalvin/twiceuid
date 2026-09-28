import 'package:flutter/material.dart';
import '../../models/rfid_tag_model.dart';
import '../theme.dart';
import 'clone_screen.dart';
import 'diagnostics_screen.dart';
import 'gate_simulator_screen.dart';
import 'saved_tags_screen.dart';
import 'scan_screen.dart';
import 'write_custom_screen.dart';

/// Main container with NavigationBar coordinating scanner, cloner, gate tester, custom writer, library, and diagnostics.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;
  RfidTagModel? _pendingCloneTag;
  RfidTagModel? _pendingGateMasterTag;

  void _navigateToCloneWithTag(RfidTagModel tag) {
    setState(() {
      _pendingCloneTag = tag;
      _currentIndex = 1; // Switch to CloneScreen tab
    });
  }

  void _navigateToGateTesterWithTag(RfidTagModel tag) {
    setState(() {
      _pendingGateMasterTag = tag;
      _currentIndex = 2; // Switch to GateSimulatorScreen tab
    });
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      ScanScreen(
        onCloneRequested: _navigateToCloneWithTag,
        onGateTestRequested: _navigateToGateTesterWithTag,
      ),
      CloneScreen(
        key: ValueKey(_pendingCloneTag?.id ?? 'default_clone'),
        preselectedSourceTag: _pendingCloneTag,
      ),
      GateSimulatorScreen(
        key: ValueKey(_pendingGateMasterTag?.id ?? 'default_gate'),
        preselectedMasterTag: _pendingGateMasterTag,
      ),
      const WriteCustomScreen(),
      SavedTagsScreen(
        onCloneRequested: _navigateToCloneWithTag,
        onGateTestRequested: _navigateToGateTesterWithTag,
      ),
      const DiagnosticsScreen(),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: screens,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.sensors),
            selectedIcon: Icon(Icons.sensors, color: AppTheme.cyanAccent),
            label: 'Scan',
          ),
          NavigationDestination(
            icon: Icon(Icons.copy_all),
            selectedIcon: Icon(Icons.copy_all, color: AppTheme.cyanAccent),
            label: 'Clone',
          ),
          NavigationDestination(
            icon: Icon(Icons.door_sliding_outlined),
            selectedIcon: Icon(Icons.door_sliding, color: AppTheme.cyanAccent),
            label: 'Gate Test',
          ),
          NavigationDestination(
            icon: Icon(Icons.edit_note),
            selectedIcon: Icon(Icons.edit_note, color: AppTheme.cyanAccent),
            label: 'Write',
          ),
          NavigationDestination(
            icon: Icon(Icons.folder_special),
            selectedIcon: Icon(Icons.folder_special, color: AppTheme.cyanAccent),
            label: 'Library',
          ),
          NavigationDestination(
            icon: Icon(Icons.terminal),
            selectedIcon: Icon(Icons.terminal, color: AppTheme.cyanAccent),
            label: 'Diagnostics',
          ),
        ],
      ),
    );
  }
}
