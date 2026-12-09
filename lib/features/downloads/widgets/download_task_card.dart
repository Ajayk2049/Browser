import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../theme/tokens/app_radius.dart';
import '../../../theme/tokens/app_spacing.dart';
import '../../../theme/tokens/app_typography.dart';
import '../models/download_task.dart';
import '../services/download_service.dart';
import '../utils/download_file_icons.dart';
import '../utils/download_list_grouping.dart';
import 'download_status_badge.dart';

/// Production-grade 1DM+ download card supporting multithreaded chunk visualization.
/// Complies with rules.md §13, §25.1, §25.2, §25.7, and §29.2 (< 250 lines).
class DownloadTaskCard extends StatelessWidget {
  final DownloadTask task;
  final VoidCallback onDelete;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool selectionMode;
  final bool isSelected;
  final int? queuePosition;

  const DownloadTaskCard({
    super.key,
    required this.task,
    required this.onDelete,
    this.onTap,
    this.onLongPress,
    this.selectionMode = false,
    this.isSelected = false,
    this.queuePosition,
  });

  String _getFileName() {
    if (task.destinationPath.isNotEmpty) {
      final seg = task.destinationPath
          .split(RegExp(r'[/\\]'))
          .where((s) => s.isNotEmpty)
          .lastOrNull;
      if (seg != null && seg.isNotEmpty) return seg;
    }
    final urlSeg = Uri.tryParse(task.url)?.pathSegments.lastWhere(
          (s) => s.isNotEmpty,
          orElse: () => '',
        );
    return (urlSeg != null && urlSeg.isNotEmpty) ? urlSeg : 'download_${task.id}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fileName = _getFileName();
    final fileIcon = resolveDownloadFileIcon(task, fileName);

    final cardBg = isDark ? const Color(0xFF131722) : Colors.white;
    final borderColor = isSelected
        ? (isDark ? Colors.white : const Color(0xFF0F172A))
        : (isDark ? const Color(0xFF1E293B) : const Color(0xFFEDF0F5));
    final iconBg = isDark ? const Color(0xFF1E2533) : const Color(0xFFF1F5F9);
    final iconColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final trackColor = isDark ? const Color(0xFF263042) : const Color(0xFFCBD5E1);
    final trackBorder = isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    final fillColor = isDark ? Colors.white : const Color(0xFF0F172A);

    final isCompleted = task.status == DownloadStatus.completed;
    final isActive = task.status == DownloadStatus.downloading ||
        task.status == DownloadStatus.connecting ||
        task.status == DownloadStatus.paused ||
        task.status == DownloadStatus.queued ||
        task.status == DownloadStatus.linkExpired;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.x4),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: borderColor, width: isSelected ? 1.5 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: iconBg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(fileIcon, size: 20, color: iconColor),
                  ),
                  const SizedBox(width: AppSpacing.x3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fileName,
                          style: AppTypography.bodyMd.copyWith(
                            fontWeight: FontWeight.w700,
                            color: textColor,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _buildSubtitle(isCompleted),
                          style: AppTypography.bodySm.copyWith(
                            color: subColor,
                            fontWeight: FontWeight.w500,
                            fontSize: 11,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.x2),
                  selectionMode
                      ? Icon(
                          isSelected ? PhosphorIcons.checkCircleFill : PhosphorIcons.circle,
                          size: 22,
                          color: isSelected ? textColor : subColor,
                        )
                      : _buildTrailingAction(isCompleted, textColor, subColor),
                ],
              ),
              if (isActive) ...[
                const SizedBox(height: AppSpacing.x3),
                DownloadCardProgressBars(
                  task: task,
                  trackColor: trackColor,
                  trackBorder: trackBorder,
                  fillColor: fillColor,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _buildSubtitle(bool isCompleted) {
    if (isCompleted) {
      final date = formatDownloadTaskDateLabel(task);
      return '${task.fileSizeFormatted} • $date';
    }
    if (task.status == DownloadStatus.queued) {
      final pos = queuePosition != null ? ' (#$queuePosition)' : '';
      final size = task.downloadedBytes > 0
          ? '${task.downloadedSizeFormatted} / ${task.fileSizeFormatted}'
          : (task.totalBytes > 0 ? task.fileSizeFormatted : 'Waiting for slot');
      return 'In queue$pos • $size';
    }
    if (task.status == DownloadStatus.linkExpired) {
      return 'Refreshing stream link...';
    }
    if (task.status == DownloadStatus.failed) {
      return task.errorMessage?.isNotEmpty == true ? 'Error: ${task.errorMessage}' : 'Download failed';
    }
    final dl = task.downloadedSizeFormatted;
    final total = task.fileSizeFormatted;
    final speed = task.speedFormatted;
    final eta = task.etaFormatted;
    return '$dl / $total • $speed • $eta left';
  }

  Widget _buildTrailingAction(bool isCompleted, Color textColor, Color subColor) {
    if (isCompleted) {
      return Icon(PhosphorIcons.check, size: 20, color: subColor);
    }
    if (task.status == DownloadStatus.linkExpired) {
      return SizedBox(
        width: 20, height: 20,
        child: CircularProgressIndicator(strokeWidth: 2, color: textColor),
      );
    }
    if (task.status == DownloadStatus.failed) {
      return IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        icon: Icon(PhosphorIcons.arrowClockwise, size: 20, color: textColor),
        tooltip: 'Retry',
        onPressed: () => DownloadService().resumeDownload(task.id),
      );
    }
    if (task.status == DownloadStatus.queued) {
      return IconButton(
        key: Key('download_queued_action_${task.id}'),
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        tooltip: 'In queue • Tap to pause',
        icon: Icon(PhosphorIcons.hourglass, size: 21, color: textColor),
        onPressed: () => DownloadService().pauseDownload(task.id),
      );
    }

    final isDownloading = task.status == DownloadStatus.downloading || task.status == DownloadStatus.connecting;
    return IconButton(
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      tooltip: isDownloading ? 'Pause' : 'Resume',
      icon: Icon(
        isDownloading ? PhosphorIcons.pause : PhosphorIcons.play,
        size: 22,
        color: textColor,
      ),
      onPressed: () {
        if (isDownloading) {
          DownloadService().pauseDownload(task.id);
        } else {
          DownloadService().resumeDownload(task.id);
        }
      },
    );
  }
}
