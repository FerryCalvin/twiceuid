import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/rfid_tag_model.dart';
import '../theme.dart';

/// Interactive card tile displaying scanned or saved RFID / NFC card summary.
class TagCardTile extends StatelessWidget {
  final RfidTagModel tag;
  final VoidCallback? onTap;
  final VoidCallback? onClone;
  final VoidCallback? onGateTest;
  final VoidCallback? onFavoriteToggle;
  final VoidCallback? onDelete;

  const TagCardTile({
    super.key,
    required this.tag,
    this.onTap,
    this.onClone,
    this.onGateTest,
    this.onFavoriteToggle,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Bar: Card Name, Frequency Chip, and Favorite Icon
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.cyanAccent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppTheme.cyanAccent.withValues(alpha: 0.3),
                      ),
                    ),
                    child: const Icon(
                      Icons.contactless,
                      color: AppTheme.cyanAccent,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tag.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tag.cardType,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: Colors.grey.shade400,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (onFavoriteToggle != null)
                    IconButton(
                      icon: Icon(
                        tag.isFavorite ? Icons.star : Icons.star_border,
                        color: tag.isFavorite ? AppTheme.amberAccent : Colors.white38,
                      ),
                      onPressed: onFavoriteToggle,
                      tooltip: 'Toggle Favorite',
                    ),
                ],
              ),
              const SizedBox(height: 14),

              // UID Container (Copyable)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF090D13),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.darkBorder),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'UID: ',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            color: Colors.white38,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          tag.id,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13,
                            color: AppTheme.cyanAccent,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.0,
                          ),
                        ),
                      ],
                    ),
                    InkWell(
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: tag.id));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('UID copied: ${tag.id}'),
                            duration: const Duration(seconds: 1),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                      child: const Icon(
                        Icons.copy,
                        size: 16,
                        color: Colors.white54,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Bottom Badges: Frequency, Memory Size, Writable, Cloned count
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _BadgeChip(
                    label: tag.frequency,
                    icon: Icons.wifi_tethering,
                    color: AppTheme.emeraldAccent,
                  ),
                  if (tag.memorySize != null)
                    _BadgeChip(
                      label: '${tag.memorySize} B',
                      icon: Icons.memory,
                      color: AppTheme.purpleAccent,
                    ),
                  _BadgeChip(
                    label: tag.isWritable ? 'Writable' : 'Locked',
                    icon: tag.isWritable ? Icons.edit : Icons.lock,
                    color: tag.isWritable ? AppTheme.cyanAccent : Colors.grey,
                  ),
                  if (tag.cloneCount > 0)
                    _BadgeChip(
                      label: 'Cloned ${tag.cloneCount}x',
                      icon: Icons.copy_all,
                      color: AppTheme.amberAccent,
                    ),
                ],
              ),

              if (onClone != null || onDelete != null || onGateTest != null) ...[
                const SizedBox(height: 12),
                const Divider(color: AppTheme.darkBorder, height: 1),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (onDelete != null)
                      TextButton.icon(
                        icon: const Icon(Icons.delete_outline, size: 16, color: AppTheme.crimsonAccent),
                        label: const Text('Delete', style: TextStyle(color: AppTheme.crimsonAccent, fontSize: 13)),
                        onPressed: onDelete,
                      ),
                    const Spacer(),
                    if (onGateTest != null) ...[
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.amberAccent,
                          side: const BorderSide(color: AppTheme.amberAccent),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          minimumSize: Size.zero,
                        ),
                        icon: const Icon(Icons.door_sliding, size: 15),
                        label: const Text('Gate Test', style: TextStyle(fontSize: 12)),
                        onPressed: onGateTest,
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (onClone != null)
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          minimumSize: Size.zero,
                        ),
                        icon: const Icon(Icons.copy_all, size: 16),
                        label: const Text('Clone', style: TextStyle(fontSize: 13)),
                        onPressed: onClone,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _BadgeChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;

  const _BadgeChip({
    required this.label,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
