import 'package:flutter/material.dart';
import '../models/download_task.dart';

/// Reusable details row and card widgets for download details screens.
/// Complies with rules.md §13, §29.2 (< 250 lines).
class DownloadDetailComponents {
  static String buildProgressSummary(DownloadTask task) {
    switch (task.status) {
      case DownloadStatus.completed:
        return 'Completed in ${task.elapsedFormatted}';
      case DownloadStatus.queued:
        return 'In queue • Waiting for open slot';
      case DownloadStatus.paused:
        return 'Paused';
      case DownloadStatus.connecting:
        return 'Connecting...';
      case DownloadStatus.linkExpired:
        return 'Refreshing stream link...';
      case DownloadStatus.failed:
        return task.errorMessage?.isNotEmpty == true ? task.errorMessage! : 'Failed';
      default:
        return '${task.etaFormatted} left • ${task.speedFormatted}';
    }
  }
  static Widget buildProgressBar({required double progress, required bool isDark}) {
    final trackColor = isDark ? const Color(0xFF263042) : const Color(0xFFCBD5E1);
    final trackBorder = isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    final fillColor = isDark ? Colors.white : const Color(0xFF0F172A);
    return Container(
      width: double.infinity,
      height: 8.0,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(5.0),
        border: Border.all(color: trackBorder, width: 1.0),
      ),
      child: FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: progress.clamp(0.0, 1.0),
        child: Container(color: fillColor),
      ),
    );
  }

  static Widget buildSectionLabel(String text, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4.0),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: 11.0,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: color,
        ),
      ),
    );
  }

  static Widget buildStatBox(String caption, String value, Color fgColor, Color subColor, bool isDark, [VoidCallback? onTap]) {
    final box = Container(
      padding: const EdgeInsets.symmetric(vertical: 10.0, horizontal: 8.0),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F121A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10.0),
      ),
      child: Column(
        children: [
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w700, color: fgColor)),
          const SizedBox(height: 2.0),
          Text(caption, style: TextStyle(fontFamily: 'Inter', fontSize: 10, fontWeight: FontWeight.w700, color: subColor)),
        ],
      ),
    );
    return Expanded(
      child: onTap != null
          ? InkWell(onTap: onTap, borderRadius: BorderRadius.circular(10.0), child: box)
          : box,
    );
  }

  static Widget buildDetailRow(String label, String value, Color fgColor, Color subColor, {bool isPath = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(label, style: TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w500, color: subColor)),
          const SizedBox(width: 16.0),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              maxLines: isPath ? 2 : 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w600, color: fgColor),
            ),
          ),
        ],
      ),
    );
  }

  static Widget buildDivider(Color color) => Divider(height: 1, thickness: 1, color: color);

  static Widget buildCircleButton(IconData icon, Color fg, bool isDark, VoidCallback onTap) => Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131722) : Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: isDark ? const Color(0xFF1E293B) : const Color(0xFFEDF0F5)),
        ),
        child: IconButton(padding: EdgeInsets.zero, icon: Icon(icon, size: 20, color: fg), onPressed: onTap),
      );

  static Widget buildMenuCircleButton<T>({
    required IconData icon,
    required Color fg,
    required bool isDark,
    required List<PopupMenuEntry<T>> items,
    required ValueChanged<T> onSelected,
  }) =>
      Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131722) : Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: isDark ? const Color(0xFF1E293B) : const Color(0xFFEDF0F5)),
        ),
        child: PopupMenuButton<T>(
          padding: EdgeInsets.zero,
          color: isDark ? const Color(0xFF131722) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: isDark ? const Color(0xFF1E293B) : const Color(0xFFEDF0F5)),
          ),
          icon: Icon(icon, size: 20, color: fg),
          onSelected: onSelected,
          itemBuilder: (_) => items,
        ),
      );

  static Widget buildBottomActionBar({
    required BuildContext context,
    required Color scaffoldBg,
    required Color borderColor,
    required Color fgColor,
    required bool isDark,
    required bool isDownloading,
    required bool isCompleted,
    bool isQueued = false,
    required VoidCallback onTogglePlayPause,
    required VoidCallback onShare,
    required VoidCallback onDelete,
  }) {
    final canPause = isDownloading || isQueued;
    return Container(
      color: scaffoldBg,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131722) : Colors.white,
          borderRadius: BorderRadius.circular(16.0),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _buildActionItem(
              icon: isCompleted
                  ? Icons.refresh
                  : (isQueued ? Icons.hourglass_empty : (isDownloading ? Icons.pause : Icons.play_arrow)),
              label: isCompleted ? 'Redownload' : (canPause ? 'Pause' : 'Resume'),
              color: fgColor,
              onTap: onTogglePlayPause,
            ),
            Container(width: 1, height: 28, color: borderColor),
            _buildActionItem(
              icon: Icons.share,
              label: 'Share',
              color: isCompleted ? fgColor : fgColor.withValues(alpha: 0.35),
              onTap: isCompleted ? onShare : null,
            ),
            Container(width: 1, height: 28, color: borderColor),
            _buildActionItem(
              icon: Icons.delete_outline,
              label: 'Delete',
              color: const Color(0xFFEF4444),
              onTap: onDelete,
            ),
          ],
        ),
      ),
    );
  }

  static Widget _buildActionItem({required IconData icon, required String label, required Color color, required VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w600, color: color)),
          ],
        ),
      ),
    );
  }
}

