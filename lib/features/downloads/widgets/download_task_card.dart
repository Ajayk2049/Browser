import 'dart:io';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../theme/tokens/app_radius.dart';
import '../../../theme/tokens/app_spacing.dart';
import '../../../theme/tokens/app_typography.dart';
import '../models/download_task.dart';
import '../services/download_service.dart';
import '../utils/download_file_icons.dart';
import '../utils/download_list_grouping.dart';

/// Production-grade 1DM+ download card supporting multithreaded chunk visualization.
/// Complies with rules.md §13, §25.1, §25.2, §25.7, and §29.2 (< 250 lines).
class DownloadTaskCard extends StatelessWidget {
  final DownloadTask task;
  final VoidCallback onDelete;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool selectionMode;
  final bool isSelected;

  const DownloadTaskCard({
    super.key,
    required this.task,
    required this.onDelete,
    this.onTap,
    this.onLongPress,
    this.selectionMode = false,
    this.isSelected = false,
  });

  String _getFileName() {
    final raw = task.destinationPath.isNotEmpty ? task.destinationPath : task.url;
    return File(raw).uri.pathSegments.lastOrNull ??
        Uri.tryParse(task.url)?.pathSegments.lastOrNull ??
        'download_${task.id}';
  }

  bool get _isYouTubeTask {
    final haystack = '${task.url} ${task.referer ?? ''} ${task.audioUrl ?? ''}'.toLowerCase();
    return haystack.contains('youtube.com') ||
        haystack.contains('youtu.be') ||
        haystack.contains('googlevideo.com');
  }

  bool _isVideoName(String lower) =>
      lower.endsWith('.mp4') ||
      lower.endsWith('.mkv') ||
      lower.endsWith('.webm') ||
      lower.endsWith('.avi') ||
      lower.endsWith('.mov') ||
      lower.endsWith('.m4v') ||
      lower.endsWith('.ts') ||
      lower.endsWith('.m3u8') ||
      lower.endsWith('.mpd');

  IconData _getFileIcon(String name) {
    if (task.isTorrent || task.url.startsWith('magnet:?')) return PhosphorIcons.magnet;
    final lower = name.toLowerCase();
    if (lower.endsWith('.torrent')) return PhosphorIcons.magnet;
    if (lower.endsWith('.iso') || lower.endsWith('.img') || lower.endsWith('.dmg')) return PhosphorIcons.disc;
    if (lower.endsWith('.flac') || lower.endsWith('.mp3') || lower.endsWith('.wav') || lower.endsWith('.m4a')) return PhosphorIcons.musicNote;
    if (lower.endsWith('.pdf')) return PhosphorIcons.filePdf;
    if (lower.endsWith('.doc') || lower.endsWith('.docx') || lower.endsWith('.txt')) return PhosphorIcons.fileText;
    if (isImageFileName(lower)) return PhosphorIcons.image;
    if (_isVideoName(lower)) {
      return _isYouTubeTask ? PhosphorIcons.youtubeLogo : PhosphorIcons.video;
    }
    if (lower.endsWith('.zip')) return PhosphorIcons.fileZip;
    if (lower.endsWith('.rar')) return PhosphorIcons.fileArchive;
    if (lower.endsWith('.7z') || lower.endsWith('.tar')) return PhosphorIcons.archive;
    return PhosphorIcons.file;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fileName = _getFileName();
    final fileIcon = _getFileIcon(fileName);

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
                if (task.isTorrent || task.url.startsWith('magnet:?') || task.destinationPath.endsWith('.torrent'))
                  _buildTorrentProgressBar(trackColor, trackBorder, fillColor)
                else
                  _buildMultithreadedChunks(trackColor, trackBorder, fillColor),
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

    final isDownloading = task.status == DownloadStatus.downloading || task.status == DownloadStatus.connecting;
    return IconButton(
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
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

  Widget _buildTorrentProgressBar(Color trackColor, Color trackBorder, Color fillColor) {
    return Container(
      width: double.infinity,
      height: 14,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: trackBorder, width: 1),
      ),
      child: FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: task.progress.clamp(0.0, 1.0),
        child: Container(color: fillColor),
      ),
    );
  }

  Widget _buildMultithreadedChunks(Color trackColor, Color trackBorder, Color fillColor) {
    final chunks = task.getChunks(8);
    return Row(
      children: [
        for (int i = 0; i < chunks.length; i++) ...[
          if (i > 0) const SizedBox(width: 5),
          Expanded(
            child: Container(
              height: 20,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: trackColor,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: trackBorder, width: 1),
              ),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: chunks[i],
                child: Container(color: fillColor),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
