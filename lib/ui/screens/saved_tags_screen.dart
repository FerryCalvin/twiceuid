import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/rfid_tag_model.dart';
import '../../services/tag_storage_service.dart';
import '../theme.dart';
import '../widgets/tag_card_tile.dart';

/// Tag Library screen for browsing, managing, exporting, and quick-cloning saved RFID tags.
class SavedTagsScreen extends StatefulWidget {
  final Function(RfidTagModel tag)? onCloneRequested;
  final Function(RfidTagModel tag)? onGateTestRequested;

  const SavedTagsScreen({
    super.key,
    this.onCloneRequested,
    this.onGateTestRequested,
  });

  @override
  State<SavedTagsScreen> createState() => _SavedTagsScreenState();
}

class _SavedTagsScreenState extends State<SavedTagsScreen> {
  final TagStorageService _storageService = TagStorageService.instance;
  final TextEditingController _searchController = TextEditingController();

  List<RfidTagModel> _allTags = [];
  String _selectedFilter = 'All'; // All, Favorites, MIFARE, NTAG

  @override
  void initState() {
    super.initState();
    _loadTags();
    _searchController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _loadTags() {
    setState(() {
      _allTags = _storageService.getTags();
    });
  }

  List<RfidTagModel> get _filteredTags {
    final query = _searchController.text.trim().toLowerCase();
    return _allTags.where((tag) {
      final matchesQuery = query.isEmpty ||
          tag.name.toLowerCase().contains(query) ||
          tag.id.toLowerCase().contains(query) ||
          tag.cardType.toLowerCase().contains(query);

      if (!matchesQuery) return false;

      switch (_selectedFilter) {
        case 'Favorites':
          return tag.isFavorite;
        case 'MIFARE':
          return tag.cardType.toLowerCase().contains('mifare');
        case 'NTAG':
          return tag.cardType.toLowerCase().contains('ntag');
        default:
          return true;
      }
    }).toList();
  }

  void _exportTagsAsJson() {
    final jsonString = const JsonEncoder.withIndent('  ').convert(
      _allTags.map((t) => t.toJson()).toList(),
    );
    Clipboard.setData(ClipboardData(text: jsonString));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Exported ${_allTags.length} tags as JSON to clipboard!'),
        backgroundColor: AppTheme.emeraldAccent,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _deleteTag(RfidTagModel tag) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.darkCard,
        title: const Text('Delete Tag?'),
        content: Text('Are you sure you want to remove "${tag.name}" (${tag.id}) from your library?'),
        actions: [
          TextButton(
            child: const Text('Cancel', style: TextStyle(color: Colors.white70)),
            onPressed: () => Navigator.pop(context, false),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.crimsonAccent),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _storageService.deleteTag(tag.id);
      _loadTags();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tags = _filteredTags;

    return Scaffold(
      appBar: AppBar(
        title: const Text('TAG LIBRARY'),
        actions: [
          IconButton(
            icon: const Icon(Icons.download, size: 20),
            tooltip: 'Export Library (JSON)',
            onPressed: _allTags.isEmpty ? null : _exportTagsAsJson,
          ),
        ],
      ),
      body: Column(
        children: [
          // Search & Filter Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search by card name, UID, or type...',
                prefixIcon: const Icon(Icons.search, color: AppTheme.cyanAccent),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () => _searchController.clear(),
                      )
                    : null,
              ),
            ),
          ),

          // Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: ['All', 'Favorites', 'MIFARE', 'NTAG'].map((filter) {
                final isSelected = _selectedFilter == filter;
                return Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: FilterChip(
                    label: Text(filter),
                    selected: isSelected,
                    onSelected: (selected) {
                      setState(() => _selectedFilter = filter);
                    },
                    backgroundColor: AppTheme.darkCard,
                    selectedColor: AppTheme.cyanAccent.withValues(alpha: 0.2),
                    checkmarkColor: AppTheme.cyanAccent,
                    labelStyle: TextStyle(
                      color: isSelected ? AppTheme.cyanAccent : Colors.white70,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    ),
                    side: BorderSide(
                      color: isSelected ? AppTheme.cyanAccent : AppTheme.darkBorder,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 8),

          // Tag List
          Expanded(
            child: tags.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.folder_open, size: 48, color: Colors.white24),
                        const SizedBox(height: 12),
                        Text(
                          _allTags.isEmpty
                              ? 'No cards saved yet.\nUse Scanner to scan your first RFID card!'
                              : 'No matching cards found for "$_selectedFilter"',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white54, height: 1.4),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    itemCount: tags.length,
                    itemBuilder: (context, index) {
                      final tag = tags[index];
                      return TagCardTile(
                        tag: tag,
                        onFavoriteToggle: () async {
                          await _storageService.toggleFavorite(tag.id);
                          _loadTags();
                        },
                        onDelete: () => _deleteTag(tag),
                        onGateTest: () {
                          if (widget.onGateTestRequested != null) {
                            widget.onGateTestRequested!(tag);
                          }
                        },
                        onClone: () {
                          if (widget.onCloneRequested != null) {
                            widget.onCloneRequested!(tag);
                          }
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
