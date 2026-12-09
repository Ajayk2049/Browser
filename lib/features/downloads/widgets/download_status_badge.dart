import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../theme/tokens/app_radius.dart';
import '../../../theme/tokens/app_spacing.dart';
import '../../../theme/tokens/app_typography.dart';
import '../models/download_task.dart';

/// Monochrome summary banner displayed above the download list while tasks are
/// waiting in the concurrency queue.
/// Complies with rules.md §13, §25.1, §25.2, and §29.2 (< 250 lines).
class DownloadsQueueBanner extends StatelessWidget {
  final int queuedCount;
  final String maxConcurrentLabel;
  final bool isDark;

  const DownloadsQueueBanner({
    super.key,
    required this.queuedCount,
    required this.maxConcurrentLabel,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    if (queuedCount <= 0) return const SizedBox.shrink();

    final cardBg = isDark ? const Color(0xFF131722) : Colors.white;
    final borderColor = isDark ? const Color(0xFF1E293B) : const Color(0xFFEDF0F5);
    final fgColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final iconBg = isDark ? const Color(0xFF1E2533) : const Color(0xFFF1F5F9);
    final noun = queuedCount == 1 ? 'download' : 'downloads';

    return Container(
      key: const Key('downloads_queue_banner'),
      margin: const EdgeInsets.only(bottom: AppSpacing.x3),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x3, vertical: 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
            child: Icon(PhosphorIcons.hourglass, size: 16, color: fgColor),
          ),
          const SizedBox(width: AppSpacing.x3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$queuedCount $noun in queue',
                  style: AppTypography.bodySm.copyWith(
                    fontWeight: FontWeight.w700,
                    color: fgColor,
                  ),
                ),
                Text(
                  'Max $maxConcurrentLabel active • Starts automatically when a slot opens',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyXs.copyWith(
                    fontSize: 11,
                    color: subColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared progress bars used by [DownloadTaskCard] for torrent and multi-part tasks.
class DownloadCardProgressBars extends StatelessWidget {
  final DownloadTask task;
  final Color trackColor;
  final Color trackBorder;
  final Color fillColor;

  const DownloadCardProgressBars({
    super.key,
    required this.task,
    required this.trackColor,
    required this.trackBorder,
    required this.fillColor,
  });

  Widget _track(double widthFactor, double height) => Container(
        width: double.infinity,
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: trackColor,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: trackBorder, width: 1),
        ),
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: widthFactor,
          child: Container(color: fillColor),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final isTor = task.isTorrent || task.url.startsWith('magnet:?') || task.destinationPath.endsWith('.torrent');
    if (isTor) return _track(task.progress.clamp(0.0, 1.0), 14);
    final chunks = task.getChunks(8);
    return Row(
      children: [
        for (int i = 0; i < chunks.length; i++) ...[
          if (i > 0) const SizedBox(width: 5),
          Expanded(child: _track(chunks[i], 20)),
        ],
      ],
    );
  }
}
