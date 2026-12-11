import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../theme/tokens/app_radius.dart';
import '../../../theme/tokens/app_spacing.dart';
import '../../../theme/tokens/app_typography.dart';
import '../models/torrent_inspection.dart';

/// Displays the individual files inside a torrent and their live download progress.
class TorrentFilesProgressCard extends StatelessWidget {
  final List<TorrentFileEntry> files;
  final bool isDark;

  const TorrentFilesProgressCard({
    super.key,
    required this.files,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    if (files.isEmpty) return const SizedBox.shrink();

    final colorScheme = Theme.of(context).colorScheme;
    final cardBg = isDark ? const Color(0xFF131722) : colorScheme.surfaceContainerLowest;
    final borderColor = isDark ? const Color(0xFF1E293B) : colorScheme.outlineVariant.withValues(alpha: 0.5);
    final trackBg = isDark ? const Color(0xFF263042) : const Color(0xFFE2E8F0);

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppRadius.m3Md),
        border: Border.all(color: borderColor),
      ),
      padding: const EdgeInsets.all(AppSpacing.x4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'FILES (${files.length})',
            style: AppTypography.bodyXs.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.x3),
          for (var i = 0; i < files.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.x3),
            _FileProgressRow(
              file: files[i],
              colorScheme: colorScheme,
              trackBg: trackBg,
            ),
          ],
        ],
      ),
    );
  }
}

class _FileProgressRow extends StatelessWidget {
  final TorrentFileEntry file;
  final ColorScheme colorScheme;
  final Color trackBg;

  const _FileProgressRow({
    required this.file,
    required this.colorScheme,
    required this.trackBg,
  });

  @override
  Widget build(BuildContext context) {
    final pct = (file.progress * 100).toStringAsFixed(file.progress >= 1.0 ? 0 : 1);
    final sizeText =
        '${_formatBytes(file.downloadedBytes)} / ${_formatBytes(file.sizeBytes)}';
    final displayName = file.name.isNotEmpty ? file.name : file.path;

    return Opacity(
      opacity: file.isSelected ? 1.0 : 0.55,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                file.isSelected ? PhosphorIcons.file : PhosphorIcons.prohibit,
                size: 16,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: AppSpacing.x2),
              Expanded(
                child: Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodySm.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.x2),
              Text(
                file.isSelected ? '$pct%' : 'Skipped',
                style: AppTypography.bodyXs.copyWith(
                  fontWeight: FontWeight.w600,
                  color: file.progress >= 1.0 ? colorScheme.primary : colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: LinearProgressIndicator(
              value: file.isSelected ? file.progress : 0.0,
              minHeight: 5,
              backgroundColor: trackBg,
              color: colorScheme.primary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            sizeText,
            style: AppTypography.bodyXs.copyWith(color: colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var val = bytes.toDouble();
    var idx = 0;
    while (val >= 1024 && idx < units.length - 1) {
      val /= 1024;
      idx++;
    }
    return idx == 0 ? '$bytes B' : '${val.toStringAsFixed(1)} ${units[idx]}';
  }
}
